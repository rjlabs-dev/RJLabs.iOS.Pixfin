import Analytics
import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import WalkReminders
#if canImport(UIKit)
import UIKit
#endif

@Reducer
public struct OnboardingFeature {

    public init() {}

    /// The tour's pages. Declared in tour order, which `OnboardingFlow.pages` follows and an
    /// arrival's `direction` is read from; `OnboardingFlow` decides which of them a reader
    /// walks.
    ///
    /// `concept` opens the tour: an iPhone drawn in code turning through the tank, the plan and
    /// the Gallery on a wheel, with the words under it crossfading as it turns
    /// (`OnboardingConceptSlide`) - the reference app's first page, with Pixfin's screens in the
    /// phone. It was a betta growing up on the tank's steps bar before that, so the first
    /// stage-up a reader sees is the meet page's now.
    ///
    /// There was a third pitch page, `depth`, between the widget page and `healthKit`: four
    /// creatures under "Who will you raise first?". It went because the paywall's first
    /// page asks the same question over every creature in the app, and nobody lingered
    /// on it - the tour's quickest page, with no creature ever tapped. Its analytics
    /// name is retired with it rather than reused. `companion` asks that question now,
    /// over every creature, and takes the answer: that page was a picture of four
    /// creatures nobody could choose.
    ///
    /// `naming` follows `companion`: the reader names the creature they chose before any
    /// price, so every later page can say its name. `meet` follows `naming`, and is the
    /// first to say it: the named creature at its first growth stage, over the tank's steps
    /// bar, which the reader drags to watch it grow up (`MeetGrowth`) - and the bridge into
    /// the questions.
    /// `companionShare` joins between meet and the questions only after the reader explores
    /// that bar. It introduces the named companion on a shareable postcard, with Continue
    /// always available; readers who leave the bar untouched go straight to goal.
    ///
    /// `goal` follows `meet`: the first of the tour's questions, what the reader wants from
    /// walking, which the plan page hands back to them at the end. `activity` follows `goal`:
    /// how active the reader's days are, which sets where the plan starts when Apple Health
    /// has too little of their week to say. `obstacles` follows `activity`: what gets in the
    /// way of walking more, which the page after it answers one obstacle at a time.
    /// `howItHelps` follows `obstacles`, and is that page: a card for each obstacle the reader
    /// kept, saying what Pixfin does about it. It is on the reader's path only once the
    /// obstacles are kept (`OnboardingFlow.isOnPath`).
    ///
    /// `otherApps` follows `howItHelps`: whether the reader has tried other step or habit
    /// apps, which finds the readers who have quit one before. `otherAppsReason` follows
    /// `otherApps`, and asks those readers what made them stop. It is on the reader's path only
    /// once a yes is kept there (`OnboardingFlow.isOnPath`).
    ///
    /// `different` follows them: how Pixfin works differently from most step apps, three pairs
    /// of lines led by the reasons the reader gave for stopping, or the page's first three after
    /// a no. Every new reader walks it.
    ///
    /// `source` follows `different`: where the reader heard about Pixfin, the one question that
    /// feeds Pixfin rather than the reader. Its answer comes back on no page; it rides the
    /// tour's completion and the paywall's funnel as the channel that brought them.
    ///
    /// `placement` follows `source`: where the reader wants their companion to live - the Home
    /// Screen, the Lock Screen, the Apple Watch, or just the app - under the widget-and-watch
    /// picture the tour's widget page drew, redrawn with the reader's own companion. It
    /// replaced that page, `surface`, whose pitch people passed in under two seconds; the
    /// answer is acted on after the purchase, with the widget how-to. `surface` is retired
    /// with the page rather than reused.
    ///
    /// `walkTime` follows `healthKit`: when the reader can usually walk, and at what time - the
    /// time their walk reminder is set for. Every way off the Health page leads to it, except on
    /// the returning subscriber's path, which Health ends, and in the Settings replay, which asks
    /// nothing.
    ///
    /// `weather` follows `walkTime`: "Pip will know when it's dry", and the ask for location -
    /// When In Use, approximate is enough - so Pixfin can later tell the reader when the weather
    /// is right for a walk. Every new reader walks it, whatever they answered on the walk-time
    /// page, and the Settings replay walks it after Health, since the replay is the only way back
    /// to the prompt inside the app. Nothing is fetched yet: the page only asks.
    ///
    /// `reminders` follows `weather` once a time is kept on the walk-time page: "Pip will remind you at 12:30",
    /// and the ask for notifications that lets the reminder reach the reader. It is on the
    /// reader's path only after a time (`OnboardingFlow.isOnPath`), so "It changes day to day"
    /// leads straight on to the loader.
    ///
    /// `building` follows whichever of the two the reader left last: "Building Pip's plan", the
    /// loader, which reads the reader's week from Apple Health while a checklist of what the app
    /// does on the way to the plan ticks through, and moves on to the plan page by itself
    /// (`PlanLoader`). Every new reader walks it; the Settings replay's plan follows Health
    /// directly, and reads the week there.
    ///
    /// `plan` follows the loader: "Your plan: 4,800 steps a day", where the plan goes if the reader
    /// walks it, what it buys the companion, and the answers it was built from - set from the
    /// reader's week, or from what they said about their days when Health has too little of it. It
    /// was the `pace` page earlier in 3.0.0, which showed the plan alone and only with a week to
    /// read; `pace` is retired as a case rather than reused. It is the Settings replay's last page.
    ///
    /// `rating` follows `plan` on a new reader's path: "Pixfin is made for walkers like you", over
    /// the companion grown up, and a second after it arrives Apple's own rating dialog, asked for
    /// by the page arriving and never by a control. Taken from a second reference app, a
    /// screen-time app whose rating moment comes after its payoff and before its paywall, so
    /// everyone who enjoyed the tour is asked while nobody has seen a price. Neither the Settings
    /// replay nor a returning subscriber meets it.
    ///
    /// `commit` follows `rating`, and is a new reader's last page: "Ready to walk with Pip?" over
    /// the companion's tank, empty, and a button the reader holds down to fill it - the tank the
    /// paywall's free week then opens on (`CommitHold`). One small act of commitment just before
    /// the price, from the same second reference app, whose own last page is a button held to
    /// the same end. Its Let's go finishes the tour, and neither shorter path meets it.
    public enum Step: Hashable, CaseIterable, Sendable {
        case concept, companion, naming, meet, companionShare, goal, activity, obstacles, howItHelps, otherApps, otherAppsReason, different,
             source, placement, healthKit, walkTime, weather, reminders, building, plan, rating, commit
    }

    /// The effects that can be cut short.
    enum CancelID: Hashable, Sendable {
        /// The building page's clock. Opening the page starts it afresh, so a stale one can
        /// never tick a loader it did not start.
        case planLoader
        /// The rating page's ask for Apple's dialog, a second after the page arrives. Leaving the
        /// page inside that second cancels it, so a reader already on their way meets no dialog.
        case reviewPrompt
        /// The meet page's companion growing up a stage at a time behind the reader's drag
        /// (`MeetGrowth`): the stage-up playing, and the hold before the next one. Dragging back
        /// below a line cuts it short, and so does leaving the page.
        case meetGrowth
        /// Page one's wheel turning on to its next slide every `OnboardingConceptCarousel.interval`.
        /// Started by the page's view, which it lasts as long as, and cut short by every way off the
        /// page as well, so a turn never lands on a page the reader has left.
        case conceptCarousel
    }

    /// Whether an Apple Watch is paired with this iPhone, which decides whether the placement
    /// page offers the watch. Asked once per tour, at the meet page's Let's go (see
    /// `askWhetherAWatchIsPaired`).
    enum WatchPairing: Hashable, Sendable {
        /// Not asked yet.
        case unknown
        /// Asked, and the answer is not back.
        case asking
        case paired
        case notPaired
    }

    /// Which way the tour moved: forward on every control but the back arrow. Raw values
    /// are the analytics strings.
    enum Direction: String, Hashable, Sendable {
        case forward, back
    }

    public struct OnboardingResult: Hashable, Sendable {
        public let healthKitGranted: Bool
        /// Whether the reminders page left notifications allowed, with the reader's walk
        /// reminder set. `nil` when this run of the tour did not leave that page - "It changes
        /// day to day" chosen, the Settings replay, a returning subscriber - since it did not
        /// touch the permission then.
        public let remindersGranted: Bool?
        /// Whether the weather page left location allowed, When In Use. `nil` when this run of
        /// the tour did not leave that page - a returning subscriber, whose path skips it - since
        /// it did not touch the permission then.
        public let locationGranted: Bool?

        public init(healthKitGranted: Bool, remindersGranted: Bool? = nil, locationGranted: Bool? = nil) {
            self.healthKitGranted = healthKitGranted
            self.remindersGranted = remindersGranted
            self.locationGranted = locationGranted
        }
    }

    /// `Equatable` rather than `Hashable`: it holds the tour's answers as `@Shared`, and
    /// `Shared` is not `Hashable`. The two parents that hold it, Root and Settings, need
    /// only `Equatable`.
    @ObservableState
    public struct State: Equatable {
        var step: Step
        /// Presentation lifetime, independent of the SwiftUI view's identity.
        var didLoad = false
        var lastReportedStep: Step?
        /// Which way the last move went.
        ///
        /// The page transition reads it as a page leaves as well as when one arrives
        /// (`OnboardingPushTransition`), so every move sets it: through `move(to:_:)`,
        /// never by writing `step` alone.
        var moveDirection: Direction = .forward
        /// How many times page one's wheel has turned on this visit: the slide on its phone is
        /// `OnboardingConceptSlide(turns:)`. It only counts up while the wheel turns by itself,
        /// which is what keeps the wheel turning the same way round from the last slide to the
        /// first; a VoiceOver swipe down counts it back. Nought on every arrival at the page
        /// (`move(to:_:)`), which opens on the tank.
        var conceptTurns = 0
        /// The slides page one has shown on this visit, the first included: what Get started
        /// reports as `slides_seen`, so whether anybody watches past the first slide before
        /// moving on is answerable. Reset with `conceptTurns`.
        var conceptSlidesSeen: Set<OnboardingConceptSlide> = [.tank]
        /// Where the meet page's companion is in growing up under the reader's drag, and
        /// whether they have dragged yet. Fresh on every arrival at the page (`move(to:_:)`),
        /// as the bar's own fill is. See `MeetGrowth`.
        var meetGrowth = OnboardingFeature.MeetGrowth()
        /// Prepared only when Let's go leaves an explored growth preview. Its presence puts
        /// the optional introduction page on this run's path; it never stores walking progress.
        var companionIntroduction: CompanionIntroductionShareData?
        var healthKitConnected: Bool
        /// True when Health access is already decided but steps still aren't readable (i.e. the
        /// Connect sheet won't show — denied, or the rare granted-but-no-data case). Drives the
        /// "Open Health" CTA instead of a Connect button that would silently no-op. Detected on
        /// the appear/foreground probe (Apple hides read-auth, so it can't be read directly —
        /// `requestStatusForAuthorization` reports whether the sheet would appear).
        var healthKitAccessBlocked: Bool
        /// Whether the Health access guide (`HealthAccessGuideSheet`) is up, over the blocked
        /// Health page or the plan page's no-steps ask: how to turn on Steps for Pixfin in iOS
        /// Settings. Put up by "Open Health", taken down by its Go to Settings, its close button
        /// or a swipe. The foreground re-read on the way back is what moves the page on.
        var showsHealthAccessGuide = false
        var isRequestingPermission: Bool
        /// The reader's last week of walking, once read. `nil` until then, and after a
        /// read with nothing honest to say (see `StepPace`), when the plan page sets the plan
        /// from what the reader said about their days instead. Never reported.
        var stepPace: StepPace?
        /// True while that week is being read: on the building page, whose last row waits for
        /// it; on the way to the plan page from the Health page in the Settings replay, which
        /// waits for it rather than show the plan page without its numbers; and on a return
        /// from the Health app with Steps turned on.
        var isLoadingPace: Bool = false
        /// Whether the plan page's "How we set it" is open, showing how the daily goal is worked
        /// out and the study behind the 8,000 a day it rises toward. Closed until the reader opens
        /// it; the page's one binding besides the naming page's field.
        var showsHowWeSetIt: Bool = false
        /// The building page's loader: the rows it ticks, and how far its clock has got. `nil`
        /// until the page opens, which decides its rows (`openBuildingPage`).
        var planLoader: OnboardingFeature.PlanLoader?
        /// What iOS said about notifications as the reader reached the reminders page, read on
        /// the way to it (`remindersLoaded`): never asked, which the page's Continue asks;
        /// already allowed, which it sets the reminder for without a prompt; or declined, which
        /// iOS will not ask again, so the page offers Pixfin's notification settings and Not now
        /// instead. `nil` until read.
        ///
        /// **It decides what the page offers, and nothing the page's own answers do changes
        /// it**, so the page never swaps its controls in front of the reader in the moment
        /// before it slides away: a prompt declined leaves Continue where it was as the loader
        /// slides in. What the reader answered is `remindersGranted`. Each way to
        /// the page reads it afresh, so a page gone back to and returned to says what iOS says
        /// then.
        var notificationAuthorization: NotificationAuthorization?
        /// Today's steps, read from Health on the way to the reminders page when steps are
        /// readable, for its picture of a reminder: "2,340 steps today". `nil` without access,
        /// where the picture shows a stand-in number. Drawn and dropped: never stored, never sent.
        var todaySteps: Int?
        /// True while that answer is read: on the way to the reminders page from the walk-time
        /// page, which waits for it rather than show the page offering something it cannot do,
        /// and on the reader's return from iOS Settings, which leads on.
        var isLoadingNotifications: Bool = false
        /// True while Apple's notification prompt is up, from the reminders page's Continue.
        var isRequestingNotifications: Bool = false
        /// Set by the reminders page's Open Settings, which sends the reader to Pixfin's
        /// notification settings: their return to the app leads on, with the reminder set if
        /// notifications are on by then. Cleared on the return, and on every way to the page.
        var awaitsNotificationSettings: Bool = false
        /// Whether the reminders page left notifications allowed, with the reader's reminder
        /// set - a grant, allowed already, or turned on in Settings - or not: declined, a
        /// request that threw, or Not now. `nil` until the page is left in this run of the tour,
        /// which is also what a reader who never reaches it keeps. The completion reports it
        /// (`OnboardingResult.remindersGranted`).
        var remindersGranted: Bool?
        /// What iOS said about location as the reader reached the weather page, read on the way
        /// to it (`weatherLoaded`): never asked, which the page's Continue asks; already allowed,
        /// which Continue moves past without a prompt; or declined - denied or restricted - which
        /// iOS will not ask again, so the page offers Pixfin's Settings page and Not now instead.
        /// `nil` until read.
        ///
        /// **Unlike the reminders page's answer, the prompt changes it**: a decline in the prompt
        /// keeps the reader on the page, which then offers Settings and Not now, and a return to
        /// the foreground re-reads it (`locationStatusRefreshed`). Allowed in the prompt, or on
        /// that return, the tour leads on.
        var locationAuthorization: LocationAuthorization?
        /// True while that answer is read on the way to the page, which waits for it rather than
        /// arrive offering something it cannot do.
        var isLoadingLocation: Bool = false
        /// True while the system location prompt is up, from the weather page's Continue.
        var isRequestingLocation: Bool = false
        /// Whether the weather page left location allowed - allowed in the prompt, before the
        /// page, or in Settings - or not: Not now, or a request that could not be made. `nil`
        /// until the page is left in this run of the tour. The completion reports it
        /// (`OnboardingResult.locationGranted`). Never a location: none is read.
        var locationGranted: Bool?
        /// Set once the rating page has asked for Apple's rating dialog in this run of the tour
        /// (`reviewPromptRequested`), so a second move onto the page asks nothing. What it records
        /// is that the dialog was *asked for*, never that it showed: Apple says nothing either
        /// way, and shows it at most three times a year.
        var reviewPromptRequested: Bool = false
        /// The commit page's tank: whether it is full, whether its hold button is down, and how
        /// many times it has been pressed. The water's level is the page's own, an animation; this
        /// is what the reducer learns of it. See `CommitHold`.
        var commitHold = OnboardingFeature.CommitHold()
        var errorAlert: ErrorAlert.State
        /// Set when a Health request threw, so dismissing the resulting alert leads the reader
        /// on from the Health page, as every way off it does. Deferred to the dismissal rather
        /// than done at once because the alert has to be read against the screen the tap
        /// happened on: moving first changed the page behind the modal, so the reader never
        /// saw what they were being told about.
        var advancesAfterErrorAlert: Bool
        /// The creature chosen on the companion page, which is what enables its Continue. `nil`
        /// until a tank is tapped: nothing is preselected, because a seed would be an answer
        /// the app gave on the reader's behalf.
        ///
        /// **Held here until Continue, which writes it to the profile** - the tour's rule for
        /// every answer - so a change of mind on a page they came back to is theirs until they
        /// leave it again. The water does not wait for it, though: it follows each tap
        /// (`backdropJourneyID`), so a tank tapped shows the water it swims in, and page one
        /// keeps showing it if the reader goes back. A tour that opens on a profile which
        /// already holds a companion - one relaunched after its companion page - opens on that
        /// choice, since it is the reader's own and the water already shows it.
        var companion: Species?
        /// What is in the naming page's field, which is what enables its Continue.
        ///
        /// **Empty until the reader types**, with the chosen creature's suggested name greyed
        /// out as the field's placeholder (`Species.suggestedNameText`): nothing is named for
        /// the reader, as nothing is chosen for them on the question pages. It used to be
        /// seeded with the species' name, which made "Guppy" a name kept with one tap and
        /// took re-seeding whenever the creature changed. A name the reader typed is theirs,
        /// and stays whichever creature it goes to.
        ///
        /// **Held here until Continue, which writes it to the profile**, as every answer is.
        /// Bound to the field, so it can briefly hold what the field wrote before the reducer
        /// has made it into a name - past the cap, or with a newline - and `committedCompanionName`
        /// is what Continue keeps. A tour opened on a profile that already holds a name opens
        /// with that name in the field.
        var companionName: String = ""
        /// The goals ticked on the goal page, which is what enables its Continue. Nothing is
        /// ticked for the reader.
        ///
        /// **Held here until Continue, which writes it to the profile**, as every answer is,
        /// and seeded from the profile, so the page a reader comes back to - or a tour
        /// relaunched after it - shows what they ticked there.
        var goals = OnboardingSelection<OnboardingProfile.Goal>()
        /// The answer chosen on the activity page, which is what enables its Continue. Nothing
        /// is chosen for the reader: a row the app picked would start their plan on its guess.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the goal page's answer is.
        var activity = OnboardingSelection<OnboardingProfile.Activity>()
        /// What gets in the way of walking more, ticked on the obstacles page, which is what
        /// enables its Continue. Nothing is ticked for the reader: an obstacle the app ticked
        /// would put words in their mouth, and the page after it answers each one ticked.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the goal page's answer is.
        var obstacles = OnboardingSelection<OnboardingProfile.Obstacle>()
        /// Whether the reader has tried other step or habit apps, chosen on the other-apps page,
        /// which is what enables its Continue. Nothing is chosen for the reader: either answer
        /// the app picked would be a guess about their past.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the activity page's answer is.
        var otherApps = OnboardingSelection<OnboardingProfile.OtherApps>()
        /// What made the reader stop using the other apps they tried, chosen on the
        /// other-apps-reason page, which is what enables its Continue. Nothing is chosen for the
        /// reader: a reason the app picked would be words put in their mouth, and the page after
        /// it answers the reason given.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the activity page's answer is.
        var otherAppsReason = OnboardingSelection<OnboardingProfile.OtherAppsReason>()
        /// Where the reader heard about Pixfin, chosen on the source page, which is what enables
        /// its Continue. Nothing is chosen for the reader: a channel the app picked would credit
        /// the wrong one with bringing them, which is the one thing the answer exists to say.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the activity page's answer is.
        var source = OnboardingSelection<OnboardingProfile.Source>()
        /// Where the reader wants their companion to live, ticked on the placement page. Nothing
        /// is ticked for the reader: a place the app ticked would promise a how-to they never
        /// asked for. "Just in the app" stands only on its own (`OnboardingQuestion.isExclusive`).
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the goal page's answer is. **What the page shows and keeps is
        /// `offeredPlacements`**: this restricted to the rows on offer, so a watch ticked on an
        /// earlier run is never kept by a page drawing no watch row.
        var placements = OnboardingSelection<OnboardingProfile.Placement>()
        /// When the reader can usually walk, chosen on the walk-time page, at the time its row
        /// suggests or the one the reader set on the picker under it - none for "It changes day
        /// to day". `nil` until a row is tapped: nothing is chosen for the reader, since a time
        /// the app picked would set their reminder for them.
        ///
        /// **Held here until Continue, which writes it to the profile**, and seeded from the
        /// profile, as the activity page's answer is - the time with it, so a page the reader
        /// comes back to shows the time they set. **Its rows read it as a selection**
        /// (`walkTimeSelection`), since a time of day is not one of their options.
        var walkTime: OnboardingProfile.WalkTime?
        /// How many answers the reader has changed on the pages that draw the companion's disc
        /// at the end of the top band (`OnboardingFlow.showsCompanionBadge`): a row ticked or
        /// unticked, another row chosen, the walk-time page's picker settling on a new time. The
        /// disc hops each time it moves. A tap that changes nothing - the chosen row of a question
        /// taking one answer, tapped again - leaves it where it is, and so does an answer on a
        /// page without the disc. Every question's rows go through `changeAnswer(_:_:)`, which is
        /// what moves it.
        ///
        /// Only ever counts up, and is never reported: it is the disc's alone.
        var companionNudge = 0
        /// Whether an Apple Watch is paired, which the placement page's watch row waits for.
        var watchPairing: OnboardingFeature.WatchPairing = .unknown
        /// Set once a reader who already pays taps Skip ahead, putting them on the returning
        /// subscriber's path (`OnboardingFlow.returningPages`). Never unset: going back to the
        /// first page does not turn somebody who pays into a new reader.
        var isReturningSubscriber: Bool = false
        /// Shows a close button so the user can dismiss the tour without completing it. True only
        /// in the Settings → Replay context; false on first launch, where onboarding gates app
        /// entry and must be run through (there's deliberately no escape hatch). It is also
        /// what walks a reader down the replay's shorter path (`OnboardingFlow.replayPages`).
        let showsCloseButton: Bool
        /// The reader's answers (`OnboardingProfile`). Each question page writes its own
        /// field when its Continue is tapped, and the shell's backdrop reads the companion's
        /// journey. The Settings replay reads it and never writes it.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        /// The app-wide entitlement, read and never written. It shows page one's Skip ahead
        /// link once StoreKit has said the reader pays, whether that answer came before the
        /// page or while it was up. `SubscriptionService` is its one writer.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// The app's tank, read and never written. The Settings replay keeps no answers of its
        /// own, so a page there that says the companion's name says the running tank's
        /// (`readersCompanionName`). A first launch has none: a reinstall's tank comes back
        /// through CloudKit only once the tour is over.
        @Shared(.currentTank) var currentTank: Tank?
        /// How many tanks the reader has started, read and never written: which tank the plan
        /// page projects onto - the next one's budget, and only on a first run the first three
        /// (`plan`). Nought on a first launch, where the counter comes back through CloudKit only
        /// once the tour is over.
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        /// The running tank's steps so far, read and never written: in the Settings replay the
        /// plan page says how soon the running tank's creature grows up, from what it has left to
        /// walk (`planStepsToGrowUp`). HealthSync counts it from the running tank's start.
        @Shared(.currentLifetimeSteps) var currentLifetimeSteps: Int
        /// The walk-reminder schedule, the file the reminders sheet keeps. The reminders page
        /// writes its one reminder here when notifications are allowed (`tourReminderID`), and
        /// nothing else in the tour touches it.
        @Shared(.fileStorage(URL.walkReminders)) var reminderSchedule: [WalkReminder] = []

        public init(showsCloseButton: Bool = false) {
            self.step = .concept
            self.healthKitConnected = false
            self.healthKitAccessBlocked = false
            self.isRequestingPermission = false
            self.errorAlert = ErrorAlert.State()
            self.advancesAfterErrorAlert = false
            self.showsCloseButton = showsCloseButton
            self.companion = profile.companionSpeciesID.flatMap { CreatureCarouselRoster.species(id: $0) }
            self.companionName = profile.companionName ?? ""
            self.goals = OnboardingSelection(profile.goals ?? [])
            self.activity = OnboardingSelection(profile.activity)
            self.obstacles = OnboardingSelection(profile.obstacles ?? [])
            self.otherApps = OnboardingSelection(profile.triedOtherApps)
            self.otherAppsReason = OnboardingSelection(profile.otherAppsReasons ?? [])
            self.source = OnboardingSelection(profile.source)
            self.placements = OnboardingSelection(profile.placements ?? [])
            self.walkTime = profile.walkTime
        }
    }

    /// Two bindings: the naming page's field, which writes `companionName`, and the plan page's
    /// "How we set it", which opens and closes `showsHowWeSetIt`. Nothing on screen writes the
    /// step: only the controls move the reader, and each of them does it here.
    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        /// Shortens `companionName` to the cap and takes out any newline, one turn after the
        /// field wrote it. See the note where it is sent.
        case enforceNameLimit
        case onLoad
        /// Re-probe permission status — sent when the app returns to the foreground, so a
        /// user who granted Health access from the Health app sees the screen update on return.
        case refreshPermissionStatus
        /// Result of a permission probe — seeds `healthKitConnected` / `healthKitAccessBlocked`
        /// so a replayed tour reflects already-granted (or blocked) access.
        case permissionStatusResolved(
            healthKitConnected: Bool,
            healthBlocked: Bool
        )
        /// The visible step changed, reported by the view.
        ///
        /// Reported from the view rather than at each place the reducer moves the tour,
        /// because it moves from several - the buttons, the Health sheet resolving, the
        /// week's read landing, the back arrow - and one `onChange` catches every one of
        /// them, including any added later.
        ///
        /// It carries the step it came FROM as well as the one it arrived at, because the
        /// back arrow moves the tour backwards and an arrival from behind is not a funnel
        /// stage.
        case stepAppeared(from: Step, to: Step)
        /// The companion on the naming, meet or rating page answered a tap or a double tap,
        /// reported by the page's showcase. It changes no state - the reaction plays in the
        /// scene - and exists so the touch can be counted: whether anyone plays with the creature
        /// before they have a tank is the question the living pictures raise.
        case pitchCreatureTouched(species: Species, stage: GrowthStage, gesture: CreatureShowcaseView.Gesture)
        /// Page one's wheel starts turning on by itself, every `OnboardingConceptCarousel.interval`:
        /// sent by the page's view as it appears in the foreground with VoiceOver off, and held for
        /// as long as the view is there, whose task stops the turning when the page leaves the
        /// screen or the app leaves the foreground.
        case conceptCarouselStarted
        /// Page one's wheel turned on to its next slide. Sent by the turning's own clock.
        case conceptSlideAdvanced
        /// VoiceOver's swipe up or down on page one's words, which turns the wheel a slide either
        /// way. The wheel does not turn by itself while VoiceOver runs.
        case conceptSlideStepped(forward: Bool)
        /// A drag on the meet page's bar began, reported by the bar at every touch-down on
        /// it. The first on a visit swaps the line under the bar from its invitation to the
        /// stage's name, stops the thumb's nudge, and is counted (`onboarding_growth_dragged`).
        case meetGrowthDragBegan
        /// The growth segment under the reader's finger on the meet page's bar changed: the
        /// stage the fill has now reached. Sent only when it changes - at most once a line,
        /// never once a frame - and the companion walks toward it (`MeetGrowth`).
        case meetGrowthSegmentReached(Int)
        /// VoiceOver's swipe up or down on the meet page's bar, which moves the fill one stage
        /// line and the companion with it, as a drag across that line would. Counts as a drag.
        case meetGrowthAdjusted(MeetGrowth.Adjustment)
        /// The meet page's stage-up has played and its hold is over: the companion takes the
        /// next stage toward the fill, if the fill is still ahead of it. Sent by the walk's
        /// own clock.
        case meetGrowthStageUpFinished
        /// The introduction page's optional Share action. It opens the system sheet without
        /// advancing the tour; sharing and cancelling both leave Continue available.
        case shareCompanionTapped
        /// The commit page's hold button went down: its tank's water starts rising. Counted
        /// (`CommitHold.presses`), and the first press on the page is reported
        /// (`onboarding_commit_started`).
        case commitHoldBegan
        /// The hold button came up, or the app left the foreground with it down: the water drains,
        /// twice as fast as it rose.
        case commitHoldEnded
        /// The commit page's tank is full: the water reached the top under a hold, or rose there
        /// through the hold button's default action, which VoiceOver, Switch Control, Voice Control
        /// and a keyboard use. Sent by the page once the rise has played. Enables Let's go, plays
        /// the payoff haptic, and is reported with the presses it took
        /// (`onboarding_commit_completed`).
        case commitFilled
        /// Forward on a page that shows something rather than asking for anything: Get
        /// started on the first, Let's go on the meet page, Continue on the how-it-helps,
        /// different and rating pages, and Let's go on the commit page, once its tank is full.
        /// The commit page's finishes the tour, as the reader's last page.
        case nextTapped
        /// A tank on the companion page was tapped, or activated under VoiceOver, choosing
        /// its creature. Tapping another changes the choice; tapping the chosen one again
        /// changes nothing.
        case companionChosen(Species)
        /// A row on the goal page was tapped, ticking that goal or unticking it. Several may
        /// be ticked. Held on the page until its Continue.
        case goalTapped(OnboardingProfile.Goal)
        /// A row on the activity page was tapped, choosing that answer in place of any other;
        /// the chosen row tapped again stays chosen. Held on the page until its Continue.
        case activityTapped(OnboardingProfile.Activity)
        /// A row on the obstacles page was tapped, ticking that obstacle or unticking it.
        /// Several may be ticked. Held on the page until its Continue.
        case obstacleTapped(OnboardingProfile.Obstacle)
        /// A row on the other-apps page was tapped, choosing that answer in place of the other;
        /// the chosen row tapped again stays chosen. Held on the page until its Continue.
        case otherAppsTapped(OnboardingProfile.OtherApps)
        /// A row on the other-apps-reason page was tapped, choosing that reason in place of any
        /// other; the chosen row tapped again stays chosen. Held on the page until its Continue.
        case otherAppsReasonTapped(OnboardingProfile.OtherAppsReason)
        /// A row on the source page was tapped, choosing that source in place of any other; the
        /// chosen row tapped again stays chosen. Held on the page until its Continue.
        case sourceTapped(OnboardingProfile.Source)
        /// A row on the placement page was tapped, ticking that place or unticking it. Several
        /// may be ticked, but "Just in the app" only on its own: ticking it clears the others,
        /// and ticking another clears it. Held on the page until its Continue.
        case placementTapped(OnboardingProfile.Placement)
        /// Whether an Apple Watch is paired, asked at the meet page's Let's go. The placement
        /// page offers the watch only when one is.
        case watchPairingResolved(Bool)
        /// A row on the walk-time page was tapped, choosing that time of day in place of any
        /// other, at the time its row suggests. The chosen row tapped again stays chosen, and
        /// keeps a time the reader set on its picker. Held on the page until its Continue.
        case walkTimeTapped(OnboardingProfile.WalkTime.Option)
        /// The time picker under the walk-time page's chosen row was moved to `hour`:`minute`.
        /// Held on the page until its Continue.
        case walkTimeChanged(hour: Int, minute: Int)
        /// "Welcome back. Skip ahead", shown once StoreKit has said the reader pays.
        /// The returning subscriber's path, without asking again.
        case skipAheadTapped
        /// The shell's back arrow: to the page before this one on the reader's path.
        case backTapped
        /// Forward without a request. On the companion page it keeps the chosen creature
        /// and moves on; on the naming page it keeps the name, refused while the name is
        /// blank; on a question page it keeps the answer, refused while there is none - and
        /// on the walk-time page reads whether notifications are allowed first, for the
        /// reminders page after a time, or after "It changes day to day" opens the loader,
        /// which reads the reader's week itself. On the Health screen, when
        /// access is already granted, it leads on with no system sheet and without the "skip"
        /// connotation, or on the returning subscriber's path finishes the tour. On the
        /// reminders page it presents Apple's notification prompt, or with notifications
        /// already allowed sets the reminder and leads on; on the plan page it moves a new
        /// reader on to the rating page, and completes the Settings replay, whose last page it
        /// is.
        case continueTapped
        /// "Not now" beside Open Health - on the Health screen when access was decided
        /// before the tour, and on the plan page when no steps came back - and beside Open
        /// Settings on the reminders page when notifications were declined before it. It is
        /// the way past that keeps each from being a lock: on the Health screen and the
        /// reminders page it leads on, as every way off those pages does, and on the plan
        /// page it leads on as that page's Continue does - to the rating page, or out of the
        /// Settings replay.
        case skipTapped
        case closeTapped
        case connectHealthTapped
        case healthAuthResponse(Result<Bool, Error>)
        /// The reader's week of steps has been read: on the building page, whose last row waits
        /// for it; on the way to the plan page from the Health page in the Settings replay; or on
        /// a return from the Health app while either page is up. `stepsReadable` is the Health
        /// answer the read started from; `pace` is `nil` for a read with nothing honest to say,
        /// or no read at all because no steps were readable.
        case paceLoaded(stepsReadable: Bool, pace: StepPace?)
        /// A beat of the building page's clock: the row being worked on ticks and the next one
        /// begins - sent with that row's slow, linear fill - or, past the last row, the clock is
        /// through it. See `PlanLoader`.
        case planLoaderAdvanced
        /// The building page has held at 100% for `PlanLoader.finishHold`, every row ticked:
        /// the tour moves on to the plan page.
        case planLoaderFinished
        /// Health access was previously decided, so `requestAuthorization()` can't re-prompt -
        /// "Open Health" puts up the guide to the switch in iOS Settings (Pixfin's own page there
        /// carries a Health row). Sent from the blocked Health screen and from the plan page when
        /// no steps came back.
        case openHealthSettingsTapped
        /// The Health access guide's Go to Settings: takes the guide down and opens Pixfin's page
        /// in iOS Settings.
        case healthAccessGuideGoToSettingsTapped
        /// Whether notifications are allowed has been read, on the way to the reminders page
        /// from the walk-time page's Continue. The tour moves when it lands, so the page arrives
        /// offering what it can do.
        /// Carries today's steps too, read in the same trip when steps are readable, so the page
        /// arrives with its picture of a reminder already saying them.
        case remindersLoaded(NotificationAuthorization, todaySteps: Int? = nil)
        /// What Apple's notification prompt answered, from the reminders page's Continue. Every
        /// answer leads on: a grant sets the reader's reminder first.
        case remindersAuthResponse(Result<Bool, Error>)
        /// Open Settings on the reminders page, drawn when notifications were declined before
        /// it and iOS will not ask again: opens Pixfin's notification settings, and the
        /// reader's return leads on (`notificationSettingsReturned`).
        case openNotificationSettingsTapped
        /// Whether notifications are allowed, read on the reader's return from the Settings the
        /// reminders page sent them to. Leads on, with the reminder set if they are.
        case notificationSettingsReturned(NotificationAuthorization)
        /// Whether location is allowed has been read, on the way to the weather page. The tour
        /// moves when it lands, so the page arrives offering what it can do. `stepsReadable` is
        /// Health's answer when the read started from the Health page - the Settings replay - and
        /// is noted in the same update that moves the tour, so the Health page never swaps its
        /// buttons in front of the reader before it slides away.
        case weatherLoaded(LocationAuthorization, stepsReadable: Bool? = nil)
        /// What the system location prompt answered, from the weather page's Continue. Allowed
        /// leads on; declined keeps the reader on the page, now offering Settings and Not now; a
        /// request that could not be made leads on with location off.
        case locationAuthResponse(Result<LocationAuthorization, Error>)
        /// Open Settings on the weather page, drawn once iOS has declined location: opens
        /// Pixfin's page in iOS Settings, where its Location row is.
        case openLocationSettingsTapped
        /// Whether location is allowed, re-read on a return to the foreground while the weather
        /// page offers Settings. Allowed by then, the tour leads on.
        case locationStatusRefreshed(LocationAuthorization)
        /// Apple's rating dialog has been asked for, a second after the rating page arrived.
        /// Sent once `requestReview()` returns, which says nothing about whether the dialog
        /// showed: the system shows it at most three times a year, and never in TestFlight.
        case reviewPromptRequested
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case completed(OnboardingResult)
        /// The user closed a replayed tour without completing it (only reachable when
        /// `showsCloseButton` is true). The parent dismisses; no result is produced.
        case dismissed
    }

    @Dependency(\.healthKitService)     var healthKitService
    // The reminders page's ask, and the reminder it sets.
    @Dependency(\.notificationsService) var notificationsService
    // The weather page's ask for location. Nothing reads a location yet.
    @Dependency(\.locationService)      var locationService
    // Only to ask for Apple's rating dialog, a second after the rating page arrives.
    @Dependency(\.reviewPromptService)  var reviewPromptService
    @Dependency(\.sharingService)       var sharingService
    // Only to ask whether an Apple Watch is paired, for the placement page's watch row.
    @Dependency(\.watchSyncService)     var watchSyncService
    @Dependency(\.openURL)              var openURL
    @Dependency(\.continuousClock)      var clock
    @Dependency(\.hapticsService)       var hapticsService
    @Dependency(\.date.now)             var now

    /// Builds every onboarding event, so `is_replay` is stamped in ONE place rather than at
    /// each of the fifteen call sites below - and so an event added later gets it by writing
    /// the same line as its neighbours rather than by remembering. Internal rather than
    /// private so the question pages' shared event (`questionAnswered`) is built here too.
    ///
    /// The tour runs twice from one install: on first launch, and again whenever the user
    /// taps Settings then Replay. Both emitted an identical stream, so `onboarding_completed`
    /// could exceed installs, a replaying user was counted twice at every funnel stage, and
    /// the completion's permission booleans read as onboarding's own outcome when a replay
    /// only reports whatever the app holds by then. A device log from 2026-09-04 has the
    /// whole failure in one session: the first run completed with
    /// `notifications_granted: false`, the user then granted notifications from the water
    /// REMINDERS sheet, and the replay completed with `true` - crediting onboarding with a
    /// permission it never asked for.
    ///
    /// `showsCloseButton` is the marker rather than a second flag because it already IS this
    /// distinction: the close button exists only in the replay context, since first-launch
    /// onboarding gates app entry and deliberately has no escape hatch.
    static func event(
        _ id: AnalyticsEventId,
        state: State,
        _ properties: [AnalyticsParameterId: AnalyticsValue] = [:]
    ) -> AnalyticsCommand {
        var properties = properties
        properties[.isReplay] = .bool(state.showsCloseButton)
        return .track(.init(id: id, properties: properties))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            // An over-long or multi-line name is let INTO state and made into a name one
            // turn later, rather than clamped here - the new-tank flow's naming step and the
            // rename sheet do the same, for the same reason.
            //
            // Clamping here runs re-entrantly inside the `TextField`'s own setter:
            // `BindingReducer()` is applying the write the field just made, so shortening the
            // value now mutates it underneath a field that has not finished committing its
            // text and will overwrite it on return. The state ends up right and the field
            // does not - a counter reading 32/32 over a field holding forty-odd characters -
            // and the net change is 32 -> 33 -> 32 inside one transaction, so nothing
            // re-renders to correct it. Hopping through `.run` puts the shortening in a later
            // transaction, once the setter's stack has unwound. The over-long text exists for
            // that one turn, which is why Continue makes the name again itself: a paste
            // followed straight away by Continue can outrun this.
            case .binding(\.companionName):
                guard state.companionName != Tank.sanitizedCompanionName(state.companionName) else {
                    return .none
                }
                return .run { send in await send(.enforceNameLimit) }

            // Counted in Characters, so an emoji or a flag costs the reader the one they see.
            // Newlines go too: the field wraps, so its Return key inserts one.
            case .enforceNameLimit:
                state.companionName = Tank.sanitizedCompanionName(state.companionName)
                return .none

            case .binding:
                return .none

            case .onLoad, .refreshPermissionStatus:
                if case .onLoad = action {
                    guard !state.didLoad else { return .none }
                    state.didLoad = true
                    state.lastReportedStep = state.step
                }
                // Seed/refresh permission status so a *replayed* tour (Settings → Replay)
                // shows an "already connected / on" confirmation, and a denied user sees the
                // "Open Settings" route, instead of a misleading Connect / Allow CTA. On a
                // clean first launch the read is not-granted, so the action buttons render
                // as expected. `.refreshPermissionStatus` (on foreground) re-reads so a user
                // who granted access in the Health app sees the screen update on return, which
                // is the whole point of the blocked-state CTA below. Steps use the
                // readable-steps probe, because Apple hides read-auth status.
                //
                // The steps probe stays a Bool here, unlike HealthSync's, Settings' and Progress'.
                // Those can read while the device is locked, where Health's store cannot be
                // opened and a failed read means nothing. This one serves a tour someone is
                // looking at, so the device is unlocked, and if a tour's view ever did load
                // out of sight, the re-read on its first activation replaces the answer.
                let probe: Effect<Action> = .run { [healthKitService] send in
                    async let stepsReadableTask = healthKitService.hasReadableSteps()
                    async let healthRequestStatusTask = healthKitService.requestStatusForAuthorization()
                    let stepsReadable = await stepsReadableTask
                    let healthRequestStatus = await healthRequestStatusTask
                    // Blocked = the sheet won't show AND steps still aren't readable. `.shouldRequest`
                    // (never asked) keeps the Connect button; readable steps mean we're connected.
                    let healthBlocked = !stepsReadable && healthRequestStatus == .unnecessary
                    await send(.permissionStatusResolved(
                        healthKitConnected: stepsReadable,
                        healthBlocked: healthBlocked
                    ))
                }
                // Back from the Settings the reminders page's Open Settings sent the reader to:
                // read whether notifications are on now, and lead on either way. Only then, on
                // that page: every other return to the foreground - Apple's own notification
                // prompt takes the app inactive and back, for one - is not the reader coming
                // back from Settings, and must not move them.
                //
                // After Health's probe rather than beside it, so the loader the return leads to
                // reads the week - and decides whether to say so - from Health's freshest answer.
                #if DEBUG
                // A tour opened straight onto its plan page (`UITestLaunchValue.onboardingPage`)
                // has had no loader to read the week: read it now, as the loader would have, so the page
                // draws the week's plan rather than the answers'.
                if case .onLoad = action, state.step == .plan, state.stepPace == nil, !state.isLoadingPace {
                    state.isLoadingPace = true
                    return .merge(probe, loadPace(readable: true))
                }
                #endif
                // Back in the foreground while the weather page offers Settings: read whether
                // location is allowed now, and lead on if it is - the reader went to Settings and
                // turned it on, or switched it on some other way. Never while the prompt is up,
                // whose own answer leads on: it takes the app inactive and back too.
                if case .refreshPermissionStatus = action,
                   state.step == .weather,
                   state.locationAuthorization?.isDeclined == true,
                   !state.isBusy {
                    // After Health's probe rather than beside it, as the reminders page's return is,
                    // so the page the return leads to reads from Health's freshest answer.
                    return .concatenate(probe, .run { [locationService] send in
                        await send(.locationStatusRefreshed(await locationService.authorizationStatus()))
                    })
                }
                guard
                    case .refreshPermissionStatus = action,
                    state.step == .reminders,
                    state.awaitsNotificationSettings,
                    !state.isBusy
                else { return probe }
                state.awaitsNotificationSettings = false
                state.isLoadingNotifications = true
                return .concatenate(probe, .run { [notificationsService] send in
                    await send(.notificationSettingsReturned(await notificationsService.authorizationStatus()))
                })

            case let .permissionStatusResolved(healthKitConnected, healthBlocked):
                // Only upgrade false → true (never downgrade a grant the user just completed
                // in-session). Blocked only applies while not connected — a readable grant
                // clears it.
                let wasConnected = state.healthKitConnected
                state.healthKitConnected = state.healthKitConnected || healthKitConnected
                state.healthKitAccessBlocked = state.healthKitConnected ? false : healthBlocked
                // Back from the Health app with Steps on while the plan page is up: read
                // the week, so the page trades its Open Health ask for the plan the week sets.
                // The page stays where it is - the reader is already on it.
                //
                // On the loader too, which read nothing with nothing readable: a reader who left
                // the app while it ran and turned Steps on meanwhile would otherwise reach the
                // plan page connected and unread, which sets the plan from their answers when
                // their week was there to read. The loader's last row waits for this read as it
                // waits for its own (`paceLoaded`).
                guard
                    state.step == .plan || state.step == .building,
                    !wasConnected,
                    state.healthKitConnected,
                    !state.isLoadingPace
                else { return .none }
                state.isLoadingPace = true
                return loadPace(readable: true)

            case .pitchCreatureTouched:
                return .none

            case .shareCompanionTapped:
                guard state.step == .companionShare, let introduction = state.companionIntroduction else {
                    return .none
                }
                return .run { [sharingService] _ in
                    await sharingService.share(.companionIntroduction(introduction))
                }

            case .conceptCarouselStarted:
                // Only page one draws the wheel. A start while one is already turning - the page's
                // view back in the foreground - replaces it, so the wheel never turns twice a beat.
                guard state.step == .concept else { return .none }
                return .run { [clock] send in
                    while !Task.isCancelled {
                        try await clock.sleep(for: OnboardingConceptCarousel.interval)
                        await send(.conceptSlideAdvanced)
                    }
                }
                .cancellable(id: CancelID.conceptCarousel, cancelInFlight: true)

            case .conceptSlideAdvanced:
                // A turn landing off the page - one sent as the page slid away - stops the turning
                // rather than moving a wheel nobody can see.
                guard state.step == .concept else { return .cancel(id: CancelID.conceptCarousel) }
                state.turnConcept(by: 1)
                return .none

            case let .conceptSlideStepped(forward):
                guard state.step == .concept else { return .none }
                state.turnConcept(by: forward ? 1 : -1)
                return .none

            case .meetGrowthDragBegan, .meetGrowthSegmentReached, .meetGrowthAdjusted, .meetGrowthStageUpFinished:
                // Worked out on a copy by `meetGrowthChange`, which the analytics map reads too,
                // so the two cannot disagree about when the companion grew up. Nothing off the
                // page or without a companion: the bar is drawn only on the meet page, over one.
                guard let change = Self.meetGrowthChange(for: action, in: state) else { return .none }
                state.meetGrowth = change.growth
                switch change.move {
                case .stays:
                    return .none
                case .back:
                    // At once, with no flourish and no haptic. A stage-up still playing, and
                    // the hold after it, give way.
                    return .cancel(id: CancelID.meetGrowth)
                case .forward:
                    return playMeetStageUp()
                }

            case .commitHoldBegan:
                // Only on the commit page, and only until its tank is full: the hold button is gone
                // from then on. A press while one is already down - a second report of the same
                // press - is not a second press.
                guard state.step == .commit, !state.commitHold.isFull, !state.commitHold.isHolding else {
                    return .none
                }
                state.commitHold.isHolding = true
                state.commitHold.presses += 1
                return .none

            case .commitHoldEnded:
                guard state.step == .commit, state.commitHold.isHolding else { return .none }
                state.commitHold.isHolding = false
                return .none

            case .commitFilled:
                // Once: the tank stays full, and a second report of it plays nothing and reports
                // nothing. The hold that filled it is over as far as the page is concerned - the
                // button goes, and Let's go takes its place.
                guard state.step == .commit, !state.commitHold.isFull else { return .none }
                state.commitHold.isFull = true
                state.commitHold.isHolding = false
                // The payoff alone, the tank's for a met daily goal: nothing grew, so not the
                // stage-up's hit.
                return .run { [hapticsService] _ in await hapticsService.dailyWalkMet() }

            case let .stepAppeared(from, to):
                // Reported for the funnel alone: the move it describes has already
                // happened.
                guard from != to, state.lastReportedStep != to else { return .none }
                state.lastReportedStep = to
                return .none

            case .nextTapped:
                switch state.step {
                case .concept:
                    state.advance()
                    // The wheel stops with the page. Its view's task would stop it as the page
                    // goes, but not before a turn could land during the push.
                    return .cancel(id: CancelID.conceptCarousel)
                case .meet:
                    // The companion's walk stops with the page. The growth itself is left as it
                    // was, so the page slides away looking as the reader left it; the next
                    // arrival starts it afresh (`move(to:_:)`).
                    // Commit eligibility on departure, so exploring the slider cannot empty
                    // the progress bar. A direct Let's go keeps the original path to goals.
                    state.companionIntroduction = nil
                    if state.meetGrowth.hasDragged,
                       let species = state.keptCompanion,
                       let name = state.keptCompanionName {
                        let repository = BundledJourneyRepository()
                        let journeyID = state.backdropJourneyID ?? repository.defaultJourney(for: species.theme).id
                        state.companionIntroduction = CompanionIntroductionShareData(
                            name: name,
                            species: species,
                            scene: repository.scene(journeyID: journeyID, theme: species.theme, progress: 0)
                        )
                    }
                    state.advance()
                    return .merge(.cancel(id: CancelID.meetGrowth), askWhetherAWatchIsPaired(&state))
                case .companionShare, .howItHelps, .different:
                    state.advance()
                    return .none
                case .rating:
                    // Leaving inside the second before Apple's dialog is asked for cancels the
                    // ask: a reader already on their way meets no dialog, and nothing is reported.
                    // It leads on to the commit page for a new reader, and would finish the tour
                    // on a path the rating page ended.
                    return .merge(.cancel(id: CancelID.reviewPrompt), finishOrMoveOn(&state))
                case .commit:
                    // Let's go, drawn once the tank is full, and refused before: the hold is the
                    // page's one ask. The page is the new reader's last, so it finishes the tour,
                    // and the paywall opens on the tank the reader has just filled.
                    guard state.commitHold.isFull else { return .none }
                    return finishOrMoveOn(&state)
                case .companion, .naming, .goal, .activity, .obstacles, .otherApps, .otherAppsReason, .source, .placement,
                     .healthKit, .walkTime, .weather, .reminders, .building, .plan:
                    return .none
                }

            case let .companionChosen(species):
                // Only the companion page draws the carousel. The creature already chosen,
                // tapped again, is not a second choice - the ring is already on it - so it
                // changes nothing, and the analytics map records nothing on the same guard.
                guard state.step == .companion, state.companion?.id != species.id else { return .none }
                state.companion = species
                return .none

            case let .goalTapped(goal):
                // Only the goal page draws these rows, so a tap arriving anywhere else is
                // stale - one landing as the page slid away - and changes nothing. A tap that
                // changes the answer hops the companion's disc (`changeAnswer`).
                guard state.step == .goal else { return .none }
                state.changeAnswer(\.goals) { $0.tap(goal) }
                return .none

            case let .activityTapped(activity):
                // The activity page's rows, on the goal page's rule: a tap arriving on any
                // other page is stale, and changes nothing.
                guard state.step == .activity else { return .none }
                state.changeAnswer(\.activity) { $0.tap(activity) }
                return .none

            case let .obstacleTapped(obstacle):
                // The obstacles page's rows, on the goal page's rule: a tap arriving on any
                // other page is stale, and changes nothing.
                guard state.step == .obstacles else { return .none }
                state.changeAnswer(\.obstacles) { $0.tap(obstacle) }
                return .none

            case let .otherAppsTapped(answer):
                // The other-apps page's rows, on the goal page's rule: a tap arriving on any
                // other page is stale, and changes nothing.
                guard state.step == .otherApps else { return .none }
                state.changeAnswer(\.otherApps) { $0.tap(answer) }
                return .none

            case let .otherAppsReasonTapped(reason):
                // The other-apps-reason page's rows, on the goal page's rule: a tap arriving on
                // any other page is stale, and changes nothing.
                guard state.step == .otherAppsReason else { return .none }
                state.changeAnswer(\.otherAppsReason) { $0.tap(reason) }
                return .none

            case let .sourceTapped(source):
                // The source page's rows, on the goal page's rule: a tap arriving on any other
                // page is stale, and changes nothing.
                guard state.step == .source else { return .none }
                state.changeAnswer(\.source) { $0.tap(source) }
                return .none

            case let .placementTapped(placement):
                // The placement page's rows, on the goal page's rule: a tap arriving on any
                // other page is stale, and changes nothing. Nor does a tap on a row the page is
                // not drawing - the watch, with no watch paired. The page draws no companion's
                // disc, its picture being the companion already, so nothing hops here.
                guard state.step == .placement, state.placementOptions.contains(placement) else { return .none }
                state.changeAnswer(\.placements) { $0.tap(placement) }
                return .none

            case let .watchPairingResolved(paired):
                // Nothing to clear when there is no watch: the page keeps only the rows it
                // offers (`offeredPlacements`), so a watch ticked on an earlier run of the tour
                // simply stops counting.
                state.watchPairing = paired ? .paired : .notPaired
                return .none

            case let .walkTimeTapped(option):
                // The walk-time page's rows, on the goal page's rule: a tap arriving on any other
                // page is stale, and changes nothing. Nor does one while the read after its
                // Continue is out - whether notifications are allowed, for the reminders page: the
                // answer is kept by then, and the page it leaves must not show another.
                guard state.step == .walkTime, !state.isBusy else { return .none }
                // The chosen row tapped again keeps the time the reader set on its picker. Any
                // other row replaces the answer, at its own suggestion - the time its picker opens
                // on, or none for "It changes day to day".
                guard state.walkTime?.option != option else { return .none }
                state.changeAnswer(\.walkTime) { $0 = .suggested(option) }
                return .none

            case let .walkTimeChanged(hour, minute):
                // Only the chosen row draws the picker, and only a row with a time, so a change
                // arriving with no time held - nothing chosen, or "It changes day to day" - or off
                // the page, or while the read after its Continue is out, is stale.
                //
                // The picker hands a time over when its wheel settles, so the companion's disc hops
                // once for each time it settles on, and not for one it already held.
                guard
                    state.step == .walkTime,
                    !state.isBusy,
                    let walkTime = state.walkTime?.at(hour: hour, minute: minute)
                else { return .none }
                state.changeAnswer(\.walkTime) { $0 = walkTime }
                return .none

            case .skipAheadTapped:
                // StoreKit has already said this reader pays, which is the only time the
                // link is drawn, so there is nothing to ask it again.
                guard state.step == .concept, state.canSkipAhead else { return .none }
                return takeReturningPath(&state)

            case .backTapped:
                // Only where the page draws the arrow - never on the loader, which moves on by
                // itself - and never while one of Apple's prompts or a read is under way: each
                // leads on by itself - the Health sheet off the Health page, the notification
                // prompt off the reminders page, the reads onto the reminders page and, in the
                // Settings replay, the plan page - and a reader taken back in the middle of it
                // would have the answer land behind them. The view disables the arrow then as well.
                //
                // Going back never undoes a system answer. The Health page a reader comes
                // back to draws what Health said - connected, or the way to the Health app
                // - rather than asking again.
                guard OnboardingFlow.showsTopChrome(on: state.step), !state.isBusy else { return .none }
                // The meet page's companion stops growing when the reader leaves it, by this
                // arrow as by its Let's go.
                let leaving = state.step
                state.goBack()
                return leaving == .meet ? .cancel(id: CancelID.meetGrowth) : .none

            case .continueTapped:
                switch state.step {
                case .healthKit:
                    // Reached only when access is already granted - a Settings replay, or
                    // a reinstall that kept its grant - so there is no sheet to show and
                    // no request to make. Not while a read or the request is already under
                    // way: either one leads on by itself.
                    //
                    // On the returning subscriber's path this finishes the tour. It is
                    // reached there when the page's steps probe answered after the reader
                    // had already left page one.
                    guard !state.isBusy else { return .none }
                    return leaveHealthKitPage(&state, readable: state.healthKitConnected)
                case .plan:
                    // On to the rating page for a new reader. In the Settings replay the plan is
                    // the last page, so the replay closes.
                    return finishOrMoveOn(&state)
                case .companion:
                    // Disabled until a tank is chosen, and refused here as well.
                    guard let species = state.companion else { return .none }
                    // The companion and the water its carousel tank is drawn in, which
                    // is what the rest of the tour swims in and the tank the purchase
                    // starts. The name field is left as it is: empty, with this creature's
                    // suggestion in it, or holding a name the reader typed for whichever
                    // creature they chose before.
                    state.$profile.withLock {
                        $0.companionSpeciesID = species.id
                        $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: species.id)
                    }
                    state.advance()
                    return .none
                case .naming:
                    // Disabled while the name is blank, and refused here as well.
                    guard let name = state.committedCompanionName else { return .none }
                    // The name the paywall's purchase starts the tank under, and every later
                    // page can say. The field keeps what the reader typed, so a page they come
                    // back to shows it.
                    state.$profile.withLock { $0.companionName = name }
                    state.advance()
                    return .none
                case .goal:
                    // Disabled until a goal is ticked, and refused here as well.
                    guard state.goals.isAnswered else { return .none }
                    // What the plan page names back to the reader. The page keeps its ticks,
                    // so one they come back to shows them.
                    let goals = state.goals.chosen
                    state.$profile.withLock { $0.goals = goals }
                    state.advance()
                    return .none
                case .activity:
                    // Disabled until an answer is chosen, and refused here as well.
                    guard let activity = state.activity.chosenOption else { return .none }
                    // Where the plan starts, and the tank's daily goal until Health has a week
                    // of the reader's steps to set one from.
                    state.$profile.withLock { $0.activity = activity }
                    state.advance()
                    return .none
                case .obstacles:
                    // Disabled until an obstacle is ticked, and refused here as well.
                    guard state.obstacles.isAnswered else { return .none }
                    // What the page after this one answers, one obstacle at a time. The page
                    // keeps its ticks, so one the reader comes back to shows them.
                    let obstacles = state.obstacles.chosen
                    state.$profile.withLock { $0.obstacles = obstacles }
                    // Kept first, since the page after this one joins the reader's path only
                    // once there are obstacles for it to answer (`OnboardingFlow.isOnPath`).
                    state.advance()
                    return .none
                case .otherApps:
                    // Disabled until an answer is chosen, and refused here as well.
                    guard let answer = state.otherApps.chosenOption else { return .none }
                    // Whether the reader has tried step or habit apps before: the question after
                    // this one, what made them stop, is asked only after a yes, and the page
                    // after that answers them either way. The page keeps its answer, so one the
                    // reader comes back to shows it.
                    //
                    // Kept first, since the page after a yes joins the reader's path only once
                    // the yes is kept (`OnboardingFlow.isOnPath`), and a no takes it off again.
                    // A reason kept on it before a no stays in the answers: this page writes its
                    // own field and nothing else.
                    state.$profile.withLock { $0.triedOtherApps = answer }
                    state.advance()
                    return .none
                case .otherAppsReason:
                    // Disabled until a reason is ticked, and refused here as well.
                    guard state.otherAppsReason.isAnswered else { return .none }
                    // What made the reader stop, which the page after this one answers. The
                    // page keeps its ticks, so one the reader comes back to shows them.
                    let reasons = state.otherAppsReason.chosen
                    state.$profile.withLock { $0.otherAppsReasons = reasons }
                    state.advance()
                    return .none
                case .source:
                    // Disabled until a source is chosen, and refused here as well.
                    guard let source = state.source.chosenOption else { return .none }
                    // Where the reader heard about Pixfin, which no page hands back: it rides the
                    // tour's completion and every step of the paywall's funnel, which read it
                    // from the answers. The page keeps its answer, so one the reader comes back
                    // to shows it.
                    state.$profile.withLock { $0.source = source }
                    state.advance()
                    return .none
                case .placement:
                    // Disabled until a place is ticked, and refused here as well - counting only
                    // the rows the page draws.
                    let placements = state.offeredPlacements
                    guard placements.isAnswered else { return .none }
                    // What the tank the purchase starts acts on, with the widget how-to. The page
                    // keeps its ticks, so one the reader comes back to shows them.
                    state.$profile.withLock { $0.placements = placements.chosen }
                    state.advance()
                    return .none
                case .walkTime:
                    // Disabled until a time of day is chosen, and refused here as well - and while
                    // the read below is out, so a second tap cannot start a second read.
                    guard !state.isBusy, let walkTime = state.walkTime else { return .none }
                    // When the reader can walk, and the time they are reminded at: what the page
                    // asking for notifications sets, and the hour the plan uses. The time never leaves the device. The page keeps its answer, so one the
                    // reader comes back to shows it.
                    //
                    // Kept first, since the reminders page joins the reader's path only once a
                    // time is kept (`OnboardingFlow.isOnPath`), and "It changes day to day" takes
                    // it off again. The weather page follows either way, and `moveOn` reads what
                    // it needs - whether location is allowed - before it arrives.
                    state.$profile.withLock { $0.walkTime = walkTime }
                    return moveOn(&state)
                case .weather:
                    // Not while the prompt is up or a read is out, the reminders page's rule.
                    guard !state.isBusy else { return .none }
                    switch state.locationAuthorization {
                    case .allowed:
                        // Allowed before the page - a Settings replay, or a reinstall that kept
                        // the grant - so there is nothing to ask: the tour leads on.
                        return leaveWeatherPage(&state, granted: true)
                    case .denied, .restricted:
                        // iOS will not show its prompt again, so the page draws Open Settings
                        // and Not now in place of a Continue, and a stray one does nothing.
                        return .none
                    case .notDetermined, nil:
                        // The system prompt, with nothing in front of it: the page's one control
                        // is this Continue, the rule Guideline 5.1.1(iv) sets.
                        state.isRequestingLocation = true
                        return .run { [locationService] send in
                            await send(.locationAuthResponse(Result {
                                try await locationService.requestWhenInUseAuthorization()
                            }))
                        }
                    }
                case .reminders:
                    // Not while the prompt is up or a read is out: each leads on by itself, and a
                    // second tap would ask twice or read twice.
                    guard !state.isBusy else { return .none }
                    switch state.notificationAuthorization {
                    case .authorized:
                        // Allowed before the page - iOS keeps the permission across a
                        // delete-and-reinstall inside its grace window - so there is no prompt to
                        // show: the reminder is set, and the tour leads on.
                        return leaveRemindersPage(&state, granted: true)
                    case .denied:
                        // Declined before the page. iOS will not show its prompt a second time,
                        // so the page draws Open Settings and Not now in place of a Continue, and
                        // a stray one does nothing.
                        return .none
                    case .notDetermined, nil:
                        // Apple's prompt, with nothing in front of it: the page's one control is
                        // this Continue, the rule Guideline 5.1.1(iv) sets. Every answer leads on.
                        state.isRequestingNotifications = true
                        return .run { [notificationsService] send in
                            await send(.remindersAuthResponse(Result {
                                try await notificationsService.requestAuthorization()
                            }))
                        }
                    }
                case .concept, .meet, .companionShare, .howItHelps, .different:
                    return .none
                case .rating:
                    // Its Continue is `nextTapped`, as on every page that asks for nothing.
                    return .none
                case .commit:
                    // Its hold button is its own control, and its Let's go is `nextTapped`.
                    return .none
                case .building:
                    // The loader draws no control: it moves on to the plan by itself.
                    return .none
                }

            case .skipTapped:
                // "Not now" beside Open Health: on the Health screen in its blocked state,
                // and on the plan page when no steps came back; and beside Open Settings on
                // the reminders page when notifications were declined before it. None is the
                // pre-request skip Guideline 5.1.1(iv) forbids - the permission is already
                // decided by the time any renders - and a way past is what keeps each ask from
                // being a lock.
                switch state.step {
                case .healthKit:
                    // Leads on, as every way off the Health page does, rather than finishing
                    // the tour: turning the Health app down leaves the rest of the tour the
                    // reader's, and the pages after this one have their own way past. On the
                    // returning subscriber's path it still finishes, since Health is their
                    // last page.
                    //
                    // Not while the request or the week's read is under way, the rule
                    // Continue keeps: either one leads on by itself, and a second way off
                    // would start a second read.
                    guard !state.isBusy else { return .none }
                    return leaveHealthKitPage(&state, readable: state.healthKitConnected)
                case .weather:
                    // Leads on with location off. Only beside Open Settings, drawn once iOS has
                    // declined for the reader, never in front of the system prompt, and not while
                    // a read or the prompt is out.
                    guard state.locationAuthorization?.isDeclined == true, !state.isBusy else { return .none }
                    return leaveWeatherPage(&state, granted: false)
                case .reminders:
                    // Leads on with nothing set, which is where declining leaves a reader too:
                    // the reminders sheet on the tank asks again whenever they want reminders.
                    // Only beside Open Settings, drawn once iOS has declined for them, never in
                    // front of Apple's prompt, and not while a read is out.
                    guard state.notificationAuthorization == .denied, !state.isBusy else { return .none }
                    return leaveRemindersPage(&state, granted: false)
                case .plan:
                    // Leads on as the page's Continue does: to the rating page for a new reader,
                    // out of the Settings replay, whose last page the plan is.
                    return finishOrMoveOn(&state)
                case .concept, .companion, .naming, .meet, .companionShare, .goal, .activity, .obstacles, .howItHelps, .otherApps,
                     .otherAppsReason, .different, .source, .placement, .walkTime, .building, .rating, .commit:
                    return .none
                }

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .connectHealthTapped:
                guard !state.isRequestingPermission else { return .none }
                state.isRequestingPermission = true
                return .run { [healthKitService] send in
                    await send(.healthAuthResponse(Result {
                        // Present/refresh the system sheet (may throw), then report
                        // "connected" from whether steps are actually readable - the
                        // one thing Pixfin asks Health for. The request's own return
                        // value is not that answer: Apple reports a sheet that was
                        // shown, not what was allowed in it. This mirrors how
                        // HealthSyncFeature arms the step observer and how
                        // SettingsFeature resolves the Health row.
                        _ = try await healthKitService.requestAuthorization()
                        return await healthKitService.hasReadableSteps()
                    }))
                }

            case .healthAuthResponse(.success(let granted)):
                // Apple's sheet resolving - granted or declined - moves the tour on: to the
                // walk-time page for a new reader, and in the Settings replay to the weather page
                // and then the plan page, which shows the plan the reader's week sets, or asks for
                // Steps with a way past.
                // Declining is still a valid choice and is never punished: the plan page's "Not
                // now" leads on as its Continue does, and the tank says the same thing under its
                // bar later.
                //
                // Nothing this page draws changes before the move - not the spinner, not the
                // connected or blocked flags. They change in the same update that moves the
                // tour on (`leaveHealthKitPage`, or `paceLoaded` when the week is read first),
                // so this page does not swap its buttons in front of the reader in the moment
                // before it slides away.
                //
                // Except on the returning subscriber's path, where Health is the last page:
                // the answer finishes the tour, and the tour's screen goes with it, so there
                // is no page left to swap anything in front of.
                return leaveHealthKitPage(&state, readable: granted)

            case let .paceLoaded(stepsReadable, pace):
                state.isRequestingPermission = false
                state.isLoadingPace = false
                let reminderGoalBefore = state.reminderGoal
                state.stepPace = pace
                state.noteHealthAnswer(stepsReadable: stepsReadable)
                // The reminder the reminders page set was queued with the goal the answers
                // gave, before the week had been read. The week sets the plan's goal, and the
                // reminder states the plan's goal, so a week that moved it queues it again.
                let requeue: Effect<Action> =
                    state.remindersGranted == true && state.reminderGoal != reminderGoalBefore
                    ? queueTourReminders(state: state)
                    : .none
                // On the loader the read is its last row's to wait on, and the loader moves the
                // tour itself: the row ticks now if the clock is already through it, and
                // otherwise the clock ticks it when it gets there.
                if state.step == .building {
                    return .merge(requeue, finishPlanLoaderIfReady(&state))
                }
                // Anywhere else it only moves the tour if the reader is still on the page the
                // read started from: the page before the plan page on their path, which is the
                // Health page in the Settings replay - a new reader's is the loader, above. A
                // return from the Health app reads the week while the plan page is already up,
                // and that read must leave the reader where they are.
                if OnboardingFlow.page(after: state.step, on: state.path) == .plan {
                    state.move(to: .plan, .forward)
                }
                return requeue

            case .planLoaderAdvanced:
                // Only on the loader, and only while it runs: a beat arriving anywhere else, or
                // after every row has ticked, is stale.
                guard state.step == .building, var loader = state.planLoader, !loader.isFinished else {
                    return .none
                }
                loader.advance(readLanded: !state.isLoadingPace)
                state.planLoader = loader
                return loader.isFinished ? holdThePlanLoader() : .none

            case .planLoaderFinished:
                // Every row ticked and the hold over: on to the plan. Guarded like a beat, so a
                // finish arriving off the loader, or for a loader not finished, moves nobody.
                guard state.step == .building, state.planLoader?.isFinished == true else { return .none }
                state.advance()
                return .none

            case .healthAuthResponse(.failure):
                // Hold the user here, show the alert, and advance when they dismiss it.
                //
                // A decline is not a failure - it returns normally and arrives as
                // `.success(false)`. So everything reaching this branch is a request that
                // could not be completed at all, and the common shape is that Apple's sheet
                // never presented: Health restricted by MDM or Screen Time on a managed
                // device, or the out-of-process sheet dying. There is then nothing on screen
                // to decline, and tapping again returns the same failure.
                //
                // So the flow must not stop here. This is the one step with no skip
                // affordance, which made it a dead end rather than a prompt: App Review hit
                // exactly that, tapping Continue six times against a
                // `_UIViewServiceHostSessionErrorDomain` failure and never reaching the app.
                //
                // Moving on is deferred to the alert's dismissal rather than done now.
                // Doing both at once is what shipped first and it read wrong: back when a
                // notifications page followed this one, the alert explaining the failure
                // appeared over *that* screen, so the backdrop and page dots changed behind
                // the modal and the transition the alert was announcing happened where
                // nobody could see it. Acknowledging the message is also the more honest
                // trigger - the user moves on when they have read why, not while they are
                // still reading it.
                //
                // **The dismissal leads on, as every way off this page does.** It used to
                // finish the tour and skip the pace page, which had nothing to show a
                // request that never happened. The rest of the tour is still the reader's,
                // though: the walk-time page, which needs nothing from Health, the loader, which
                // reads nothing with nothing readable, and then the plan page, which sets the
                // plan from the reader's answers and whose own "Not now" is the way past its ask
                // where Open Health cannot help - Health restricted on the device, the usual
                // cause, and the path App Review's managed devices take (18 of their 23 passes
                // on record). So they reach the paywall they are there to review a few taps
                // later, with nothing in the way that cannot be passed.
                //
                // This does not weaken the review rule the missing skip exists to satisfy.
                // That rule governs the *pre-request* message - the app must put the user in
                // front of Apple's own sheet instead of gating access behind its own copy -
                // and by the time this branch runs the request has already been made. It is
                // the same post-request reasoning the access-blocked recovery state below
                // uses to justify its "Not now".
                //
                // Health stays reachable afterwards: `healthKitConnected` is left false so
                // the result reports it ungranted, Settings surfaces the Apple Health row,
                // and HealthSync's launch probe picks up a grant made later in the Health app
                // without ever re-prompting. The alert says so rather than offering a retry
                // that would fail identically.
                state.isRequestingPermission = false
                state.advancesAfterErrorAlert = true
                return .send(.errorAlert(.show(
                    title: OnboardingFeature.errorTitle,
                    message: OnboardingFeature.healthKitErrorMessage
                )))

            case .errorAlert(.alert(.presented(.ok))), .errorAlert(.alert(.dismiss)):
                // The deferred half of the branch above. Guarded on the flag rather than on
                // the current step, so an error alert raised anywhere else in the flow - now
                // or added later - dismisses without moving the user. `ErrorAlert` has already
                // cleared its own alert state by the time this runs; all that is left is what
                // the dismissal owes, which is leaving the Health page the way every other way
                // off it does - or, on the returning subscriber's path, finishing the tour.
                guard state.advancesAfterErrorAlert else { return .none }
                state.advancesAfterErrorAlert = false
                return leaveHealthKitPage(&state, readable: state.healthKitConnected)

            case .openHealthSettingsTapped:
                // Access is already decided, so Health's sheet won't reappear - explain the
                // switch in iOS Settings before sending the reader there.
                state.showsHealthAccessGuide = true
                return .none

            case .healthAccessGuideGoToSettingsTapped:
                // The foreground refresh re-checks readability and clears the blocked state if
                // they turn Steps on and return.
                state.showsHealthAccessGuide = false
                return .run { [openURL] _ in
                    guard let url = await HealthAccessGuideSheet.settingsURL else { return }
                    _ = await openURL(url)
                }

            case let .remindersLoaded(authorization, todaySteps):
                state.isLoadingNotifications = false
                state.notificationAuthorization = authorization
                state.todaySteps = todaySteps
                // Only moves the tour if the reader is still on the page the read started from:
                // the page before the reminders page on their path, the weather page. Nothing
                // moves them off it while the read is out, but a read landing anywhere else must
                // leave them where they are.
                if OnboardingFlow.page(after: state.step, on: state.path) == .reminders {
                    state.move(to: .reminders, .forward)
                }
                return .none

            case let .remindersAuthResponse(.success(granted)):
                // Every answer leads on, to the loader. The page's controls stay as they are
                // until it slides away - `notificationAuthorization` keeps what it was - rather
                // than swapping for the declined state's pair in the moment before the page goes.
                state.isRequestingNotifications = false
                return leaveRemindersPage(&state, granted: granted)

            case .remindersAuthResponse(.failure):
                // A request that could not be made at all, rather than a decline, which answers
                // `false`. Nothing about it is the reader's to fix, and the reminders sheet on
                // the tank asks again whenever they want reminders, so it leads on as a decline
                // does, with nothing set and no alert. The event says it threw.
                state.isRequestingNotifications = false
                return leaveRemindersPage(&state, granted: false)

            case .openNotificationSettingsTapped:
                // Only where the page draws it - once iOS has declined for the reader, since
                // its prompt will not show a second time - and not while a read is out. The
                // reader's return leads on (`refreshPermissionStatus`).
                guard
                    state.step == .reminders,
                    state.notificationAuthorization == .denied,
                    !state.isBusy
                else { return .none }
                state.awaitsNotificationSettings = true
                return .run { [openURL] _ in
                    guard let url = WalkRemindersFeature.notificationSettingsURL else { return }
                    _ = await openURL(url)
                }

            case let .notificationSettingsReturned(authorization):
                state.isLoadingNotifications = false
                // Only on the page that sent the reader to Settings. Turned on there, the
                // reminder is set; left off, the tour leads on all the same, as Not now would:
                // going to Settings and coming back is the reader's answer, and a page that held
                // them would only ask it again.
                guard state.step == .reminders else { return .none }
                return leaveRemindersPage(&state, granted: authorization == .authorized)

            case let .weatherLoaded(authorization, stepsReadable):
                state.isLoadingLocation = false
                state.locationAuthorization = authorization
                // Health's answer, when the read started from the Health page, noted in the same
                // update that moves the tour off it.
                if let stepsReadable {
                    state.isRequestingPermission = false
                    state.noteHealthAnswer(stepsReadable: stepsReadable)
                }
                // Only moves the tour if the reader is still on the page the read started from:
                // the page before the weather page on their path. Nothing moves them off it while
                // the read is out, but a read landing anywhere else leaves them where they are.
                if OnboardingFlow.page(after: state.step, on: state.path) == .weather {
                    state.move(to: .weather, .forward)
                }
                return .none

            case let .locationAuthResponse(.success(authorization)):
                state.isRequestingLocation = false
                // Only on the page that asked. Nothing moves the reader off it while the prompt
                // is up, but an answer landing anywhere else must not move them from there.
                guard state.step == .weather else { return .none }
                switch authorization {
                case .allowed:
                    return leaveWeatherPage(&state, granted: true)
                case .denied, .restricted:
                    // The reader stays, and the page offers Pixfin's Settings page and Not now:
                    // iOS will not ask again, and Not now is the way past.
                    state.locationAuthorization = authorization
                    return .none
                case .notDetermined:
                    // The prompt went without an answer, which iOS should never do. Nothing here
                    // is the reader's to fix, so it leads on with location off rather than
                    // leaving a Continue that would ask again into the same silence.
                    return leaveWeatherPage(&state, granted: false)
                }

            case .locationAuthResponse(.failure):
                // A request that could not be made at all - Location Services off for the whole
                // device, where iOS shows its own alert and reports nothing. It never blocks the
                // tour: it leads on with location off, and the event says it threw.
                state.isRequestingLocation = false
                guard state.step == .weather else { return .none }
                return leaveWeatherPage(&state, granted: false)

            case .openLocationSettingsTapped:
                // Only where the page draws it, once iOS has declined, and not while a read is
                // out. A return with location on leads on (`locationStatusRefreshed`).
                guard
                    state.step == .weather,
                    state.locationAuthorization?.isDeclined == true,
                    !state.isBusy
                else { return .none }
                return .run { [openURL] _ in
                    guard let url = await HealthAccessGuideSheet.settingsURL else { return }
                    _ = await openURL(url)
                }

            case let .locationStatusRefreshed(authorization):
                // Only on the page that offered Settings, and only while it still does: a re-read
                // landing after the reader moved on, or while the prompt is up, is stale.
                guard
                    state.step == .weather,
                    state.locationAuthorization?.isDeclined == true,
                    !state.isBusy
                else { return .none }
                guard authorization == .allowed else {
                    state.locationAuthorization = authorization
                    return .none
                }
                return leaveWeatherPage(&state, granted: true)

            case .reviewPromptRequested:
                // Once per run: a later move onto the rating page asks nothing.
                state.reviewPromptRequested = true
                return .none

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                guard !state.didLoad else { return [] }
                // The screen first, then the step it opened on: the pair is what makes the
                // funnel's first stage countable, and every later stage arrives via
                // `stepAppeared`. A replayed tour can open past `concept`, so this reads the
                // live step rather than assuming the first one.
                //
                // No `direction`: this is the arrival that opens the tour, so there is no
                // previous step for it to have come from. Absent rather than a third value,
                // the way a property whose question does not apply is absent everywhere else
                // - and its count is the `$screen: onboarding` count regardless.
                //
                // The screen cannot carry `is_replay` (a screen command has no payload), so
                // the step view beside it is what makes the funnel's first stage filterable.
                return [
                    .screen(.onboarding),
                    Self.event(.onboardingStepViewed, state: state, [
                        .step: .string(state.step.analyticsName),
                    ]),
                ]

            case let .stepAppeared(from, to):
                guard from != to, state.lastReportedStep != to else { return [] }
                // Both steps ride on the action rather than being read from state, so the
                // event describes the move the view saw, whenever it reports it.
                //
                // `direction` because the back arrow moves the tour backwards, and an arrival
                // from behind is not a funnel stage. Read off the tour's order, which is the
                // order `Step` declares its pages in.
                //
                // What it does NOT give is a first-arrival count: a reader who goes back and
                // comes forward again arrives forward twice. Unique-user funnels are
                // unaffected either way; filtering on `forward` narrows an event-count funnel
                // without making it exact.
                //
                // No `via` any more. It said whether a control or a swipe moved the pager,
                // because a swipe could cross the Health page with Apple's sheet never shown;
                // the tour is no longer a pager, and only its controls move it.
                let direction: Direction = to.tourIndex > from.tourIndex ? .forward : .back
                return [Self.event(.onboardingStepViewed, state: state, [
                    .step:      .string(to.analyticsName),
                    .direction: .string(direction.rawValue),
                ])]

            case .continueTapped:
                // Advancing past a permission screen that was already granted. Mirrors the
                // skip cases below: with connect and skip, these are every way off a
                // permission step, and without this one a returning user passes the Health
                // page leaving no trace.
                //
                // Continue on the plan page moves a new reader on to the rating page, and reports
                // that as the pages showing something report theirs: `onboarding_next_tapped {
                // step: plan }`. In the Settings replay it can only finish the tour, and reports
                // nothing of its own there, since `onboarding_completed` says so. (It was the pace
                // page's Done, which reported nothing, when it could only ever finish.)
                //
                // Continue on the companion page reports nothing of its own either: the
                // choice reported itself when it was made, and the arrival on the next page
                // says the reader moved on with it.
                //
                // Continue on the naming page reports the name being kept, and only whether
                // it is the suggestion the empty field showed - never the name, which is the
                // reader's own text. Guarded like the reducer, so a refused tap on a blank
                // name records nothing.
                //
                // Continue on the goal page reports the question and how many goals were
                // ticked, never which: a weight goal is health data, and stays on the device.
                // Guarded like the reducer, so a refused tap with nothing ticked records
                // nothing.
                //
                // Continue on the activity page reports the question alone: an activity level
                // is fitness data and stays on the device, and a page taking one answer has no
                // count worth sending. Guarded like the reducer as well.
                //
                // Continue on the obstacles page reports the question, which obstacles were
                // ticked and how many: what gets in the way of walking is not data about the
                // reader's body, and which obstacle is most common is worth knowing. Guarded
                // like the reducer as well.
                //
                // The how-it-helps and different pages' Continue is `nextTapped`, since neither
                // page takes an answer, so nothing arriving here from them is a step.
                //
                // Continue on the other-apps page reports the question and the answer, `yes`
                // or `no`: whether somebody has used other apps is not data about their body,
                // and how many readers come from one is worth knowing. No count, on a page
                // taking one answer. Guarded like the reducer as well.
                //
                // Continue on the other-apps-reason page reports the question and the reason,
                // the other-apps page's shape: why somebody gave up an app is not data about
                // their body, and which reason is most common is worth knowing. Guarded like the
                // reducer as well.
                //
                // Continue on the source page reports the question and the source, the same
                // shape: where somebody heard about the app is not data about their body, and it
                // is the whole reason the page exists. Guarded like the reducer as well.
                //
                // Continue on the placement page reports the question, the places ticked in the
                // page's order and how many, the obstacles page's shape: where somebody wants the
                // companion to live is not data about their body, and read against widget
                // adoption later it says whether the how-to after the purchase works. Only the
                // rows the page drew count, as in the reducer, which it is guarded like.
                //
                // Continue on the walk-time page reports the question and the part of the day
                // chosen, the source page's shape, and never the time: when somebody can walk is
                // not data about their body, but the time they set is theirs to the minute, and
                // stays on the device. Guarded like the reducer, a tap during the read after it
                // included.
                //
                // Continue on the reminders page reports what it does: Apple's prompt shown, or
                // with notifications already allowed the reminder set without one, the Health
                // page's `continued`. The prompt's answer reports itself. Guarded like the
                // reducer, so a tap while a read is out, or one on a page offering Open Settings
                // instead, records nothing.
                //
                // Continue on the weather page reports what it does, the reminders page's shape:
                // the system prompt shown, or with location already allowed `continued`. The
                // prompt's answer reports itself. Never a location: the page reads none.
                //
                // The loader draws no Continue, so nothing arriving from it is a step: its
                // arrival is all it reports. Nor does the rating page: its Continue is
                // `nextTapped`. Nor the commit page, whose hold reports itself and whose Let's go
                // is `nextTapped`.
                switch state.step {
                case .healthKit:     return [Self.event(.onboardingHealthKitContinued, state: state)]
                case .plan:
                    guard OnboardingFlow.page(after: .plan, on: state.path) != nil else { return [] }
                    return [Self.event(.onboardingNextTapped, state: state, [
                        .step: .string(state.step.analyticsName),
                    ])]
                case .naming:
                    guard let name = state.committedCompanionName else { return [] }
                    return [Self.event(.onboardingCompanionNamed, state: state, [
                        .usedSuggestion: .bool(state.companion?.isSuggestedName(name) ?? false),
                    ])]
                case .goal:
                    guard state.goals.isAnswered else { return [] }
                    return [Self.questionAnswered(state.goals, state: state)]
                case .activity:
                    guard state.activity.isAnswered else { return [] }
                    return [Self.questionAnswered(state.activity, state: state)]
                case .obstacles:
                    guard state.obstacles.isAnswered else { return [] }
                    return [Self.questionAnswered(state.obstacles, state: state)]
                case .otherApps:
                    guard state.otherApps.isAnswered else { return [] }
                    return [Self.questionAnswered(state.otherApps, state: state)]
                case .otherAppsReason:
                    guard state.otherAppsReason.isAnswered else { return [] }
                    return [Self.questionAnswered(state.otherAppsReason, state: state)]
                case .source:
                    guard state.source.isAnswered else { return [] }
                    return [Self.questionAnswered(state.source, state: state)]
                case .placement:
                    let placements = state.offeredPlacements
                    guard placements.isAnswered else { return [] }
                    return [Self.questionAnswered(placements, state: state)]
                case .walkTime:
                    guard !state.isBusy, state.walkTime != nil else { return [] }
                    return [Self.questionAnswered(state.walkTimeSelection, state: state)]
                case .weather:
                    guard !state.isBusy else { return [] }
                    switch state.locationAuthorization {
                    case .allowed:              return [Self.event(.onboardingLocationContinued, state: state)]
                    case .notDetermined, nil:   return [Self.event(.onboardingLocationPrompted, state: state)]
                    case .denied, .restricted:  return []
                    }
                case .reminders:
                    guard !state.isBusy else { return [] }
                    switch state.notificationAuthorization {
                    case .authorized:           return [Self.event(.onboardingRemindersContinued, state: state)]
                    case .notDetermined, nil:   return [Self.event(.onboardingRemindersPrompted, state: state)]
                    case .denied:               return []
                    }
                case .concept, .companion, .meet, .companionShare, .howItHelps, .different, .building, .rating, .commit: return []
                }

            case let .permissionStatusResolved(healthKitConnected, _):
                // A recovery: steps readable on a return, after the tour had offered the
                // Health app - which is what `healthKitAccessBlocked` records, whether the
                // blocked Health page offered it or the plan page did. Read pre-base, where
                // the flags still describe the screen the reader left for the Health app.
                // The first probe on load is not one: it has offered nothing yet, so a
                // replay that finds access already on reports no change of mind.
                guard
                    healthKitConnected,
                    state.healthKitAccessBlocked,
                    !state.healthKitConnected
                else { return [] }
                return [Self.event(.onboardingHealthKitRecovered, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

            case let .pitchCreatureTouched(species, stage, gesture):
                // Two ids rather than a `gesture` property, the way the tank splits
                // `tank_creature_tapped` from `tank_creature_double_tapped`, and the same
                // creature context those carry: the stage as both its id and its index,
                // since ladders differ in length and neither half reads alone.
                let id: AnalyticsEventId = gesture == .doubleTap
                    ? .onboardingCreatureDoubleTapped
                    : .onboardingCreatureTapped
                return [Self.event(id, state: state, [
                    .step:               .string(state.step.analyticsName),
                    .speciesId:          .string(species.id),
                    .creatureStage:      .string(stage.id),
                    .creatureStageIndex: .int(species.growthStages.firstIndex(of: stage) ?? 0),
                ])]

            case .meetGrowthDragBegan, .meetGrowthSegmentReached, .meetGrowthAdjusted, .meetGrowthStageUpFinished:
                // The meet page's two events, each once a visit, read off the change the reducer
                // is about to make (`meetGrowthChange`) against the growth as it stands, pre-base.
                // `onboarding_growth_dragged` on the first touch of the bar, or VoiceOver's first
                // swipe on it, which is a reader trying it as surely as a drag is.
                // `onboarding_creature_grown` as the companion takes its last stage, however often
                // the reader drags it back and up again after. Page one sent it too while its betta
                // grew up there; since page one's phone came in, only this page does. Read against
                // the page's arrivals: who tried the bar, and who saw the companion grow up.
                guard
                    let change = Self.meetGrowthChange(for: action, in: state),
                    let species = state.keptCompanion
                else { return [] }
                var commands: [AnalyticsCommand] = []
                if change.growth.hasDragged, !state.meetGrowth.hasDragged {
                    commands.append(Self.event(.onboardingGrowthDragged, state: state, [
                        .step:      .string(state.step.analyticsName),
                        .speciesId: .string(species.id),
                    ]))
                }
                if change.growth.hasGrownUp, !state.meetGrowth.hasGrownUp {
                    let stage = species.growthStage(at: change.growth.drawnStage)
                    commands.append(Self.event(.onboardingCreatureGrown, state: state, [
                        .step:               .string(state.step.analyticsName),
                        .speciesId:          .string(species.id),
                        .creatureStage:      .string(stage.id),
                        .creatureStageIndex: .int(change.growth.drawnStage),
                    ]))
                }
                return commands

            case .nextTapped:
                // Guarded like the reducer: a tap that moved nobody is not a funnel step.
                // The pages that take an answer - the companion and naming pages and every
                // question - have no Next: their Continue is `continueTapped`, which reports
                // the answer, so a stray one
                // there is not a step either. The meet page's Let's go is one, since that
                // page takes no answer: `onboarding_next_tapped { step: meet }`. So are the
                // how-it-helps and different pages' Continues, which only hand answers back:
                // `onboarding_next_tapped { step: how_it_helps }` and `{ step: different }`. So is
                // the rating page's Continue, on to the commit page:
                // `onboarding_next_tapped { step: rating }`. The commit page's Let's go is one only
                // when it moves on, and only once the tank is full, which is when it is drawn: as
                // the reader's last page its Let's go finishes the tour, which
                // `onboarding_completed` reports, as the plan page's Continue does in the Settings
                // replay. The rating page's Continue follows the same rule, on a path it ended.
                //
                // A switch rather than a guard, so a page added later has to say which it is.
                switch state.step {
                case .rating:
                    guard OnboardingFlow.page(after: .rating, on: state.path) != nil else { return [] }
                case .commit:
                    guard state.commitHold.isFull, OnboardingFlow.page(after: .commit, on: state.path) != nil else {
                        return []
                    }
                case .companion, .naming, .goal, .activity, .obstacles, .otherApps, .otherAppsReason, .source, .placement,
                     .walkTime, .weather, .reminders, .building:
                    return []
                case .concept, .meet, .companionShare, .howItHelps, .different, .healthKit, .plan:
                    break
                }
                var properties: [AnalyticsParameterId: AnalyticsValue] = [
                    .step: .string(state.step.analyticsName),
                ]
                // Page one's: how many of its slides had been on screen by Get started, the first
                // included and a slide seen twice counted once - whether anybody watches the
                // wheel turn before moving on.
                if state.step == .concept {
                    properties[.slidesSeen] = .int(state.conceptSlidesSeen.count)
                }
                return [Self.event(.onboardingNextTapped, state: state, properties)]

            // Every choice, changes of mind included, the shape `paywall_creature_chosen`
            // reports: a reader who tries three tanks reports three, and the last one before
            // they move on is the companion the tour keeps. `position` is the creature's
            // place in the loop, so a pick can be read against how soon its tank drifts past.
            // Guarded like the reducer, so re-tapping the chosen tank records nothing.
            case let .companionChosen(species):
                guard state.step == .companion, state.companion?.id != species.id else { return [] }
                var properties: [AnalyticsParameterId: AnalyticsValue] = [.chosenSpeciesId: .string(species.id)]
                if let position = CreatureCarouselRoster.position(of: species.id) {
                    properties[.position] = .int(position)
                }
                return [Self.event(.onboardingCompanionChosen, state: state, properties)]

            case .skipAheadTapped:
                guard state.step == .concept, state.canSkipAhead else { return [] }
                return [Self.event(.onboardingSkipAheadTapped, state: state)]

            // Guarded like the reducer: a second tap that lands while the request is
            // still out presents nothing, so it is not a prompt.
            case .connectHealthTapped:
                guard !state.isRequestingPermission else { return [] }
                return [Self.event(.onboardingHealthKitPrompted, state: state)]

            case let .healthAuthResponse(.success(granted)):
                return [Self.event(.onboardingHealthKitResolved, state: state, [
                    .granted: .bool(granted),
                ])]

            case let .healthAuthResponse(.failure(error)):
                // A throw, not a decline - a decline resolves with `granted: false`
                // above. The code is the only thing that says which, so carry it.
                return [Self.event(.onboardingHealthKitFailed, state: state, [
                    .errorCode: .string(HealthAuthorizationFailure.analyticsCode(for: error)),
                ])]

            case .skipTapped:
                // `step` because two screens offer this pair now. Neither had fired in
                // production when the pace page arrived, so the property is on every row. The
                // plan page offers it where the pace page did, and reports `step: plan`.
                //
                // On the Health page, guarded like the reducer: a Not now refused while the
                // request or the week's read is under way moved nobody.
                //
                // On the reminders page it has an event of its own, since what is turned down
                // there is notifications: guarded like the reducer, so only the Not now the page
                // draws, beside Open Settings, and never while a read is out.
                switch state.step {
                case .healthKit where state.isBusy:
                    return []
                case .healthKit, .plan:
                    return [Self.event(.onboardingHealthKitSkipped, state: state, [
                        .step: .string(state.step.analyticsName),
                    ])]
                case .weather:
                    guard state.locationAuthorization?.isDeclined == true, !state.isBusy else { return [] }
                    return [Self.event(.onboardingLocationSkipped, state: state)]
                case .reminders:
                    guard state.notificationAuthorization == .denied, !state.isBusy else { return [] }
                    return [Self.event(.onboardingRemindersSkipped, state: state)]
                case .concept, .companion, .naming, .meet, .companionShare, .goal, .activity, .obstacles, .howItHelps, .otherApps,
                     .otherAppsReason, .different, .source, .placement, .walkTime, .building, .rating, .commit:
                    return []
                }

            case .openHealthSettingsTapped:
                return [Self.event(.onboardingHealthKitSettingsOpened, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

            case .healthAccessGuideGoToSettingsTapped:
                return [Self.event(.onboardingHealthGuideSettingsTapped, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

            case let .remindersAuthResponse(.success(granted)):
                return [Self.event(.onboardingRemindersResolved, state: state, [
                    .granted: .bool(granted),
                ])]

            case let .remindersAuthResponse(.failure(error)):
                // A throw, not a decline - a decline answers `granted: false` above - so it
                // carries the error's code so a failure never reads as a reader who said no.
                return [Self.event(.onboardingRemindersResolved, state: state, [
                    .granted: .bool(false),
                    .errorCode: .string(Self.notificationFailureCode(for: error)),
                ])]

            case .openNotificationSettingsTapped:
                // Guarded like the reducer. What the reader did there shows on their return, as
                // `onboarding_completed`'s `reminders_granted`.
                guard
                    state.step == .reminders,
                    state.notificationAuthorization == .denied,
                    !state.isBusy
                else { return [] }
                return [Self.event(.onboardingRemindersSettingsOpened, state: state)]

            // Guarded like the reducer: an answer landing off the page moved nobody.
            case let .locationAuthResponse(.success(authorization)):
                guard state.step == .weather else { return [] }
                return [Self.event(.onboardingLocationResolved, state: state, [
                    .granted: .bool(authorization == .allowed),
                ])]

            case let .locationAuthResponse(.failure(error)):
                // A throw, not a decline - a decline answers `granted: false` above - so it
                // carries the error's code, and a failure never reads as a reader who said no.
                guard state.step == .weather else { return [] }
                return [Self.event(.onboardingLocationResolved, state: state, [
                    .granted: .bool(false),
                    .errorCode: .string(Self.locationFailureCode(for: error)),
                ])]

            case .openLocationSettingsTapped:
                // Guarded like the reducer. What the reader did there shows on their return, as
                // `onboarding_completed`'s `location_granted`.
                guard
                    state.step == .weather,
                    state.locationAuthorization?.isDeclined == true,
                    !state.isBusy
                else { return [] }
                return [Self.event(.onboardingLocationSettingsOpened, state: state)]

            case .reviewPromptRequested:
                // "Requested", never "shown": Apple says nothing about whether its dialog
                // appeared, and a rating given in it is not the app's to see. The number the ask
                // exists to move is the ratings count in App Store Connect.
                return [Self.event(.onboardingReviewRequested, state: state)]

            case .shareCompanionTapped:
                guard state.step == .companionShare, let introduction = state.companionIntroduction else { return [] }
                return [Self.event(.onboardingCompanionShareTapped, state: state, [
                    .speciesId: .string(introduction.species.id),
                ])]

            case .commitHoldBegan:
                // The first press on the hold button, guarded like the reducer and read pre-base,
                // where the press being counted has not been yet. `is_replay` alone: the Settings
                // replay never reaches the page, so it is always false. Read against the page's
                // arrivals it says who tried the hold; against `onboarding_commit_completed`, many
                // starts and few completions would mean the hold is too long.
                guard
                    state.step == .commit,
                    !state.commitHold.isFull,
                    !state.commitHold.isHolding,
                    state.commitHold.presses == 0
                else { return [] }
                return [Self.event(.onboardingCommitStarted, state: state)]

            case .commitFilled:
                // The tank is full, once, guarded like the reducer. `attempts` is the presses it
                // took, the one that filled it included - counted as each began, so the pre-base
                // count already holds it - and 0 through the hold button's default action alone,
                // which is not a press.
                guard state.step == .commit, !state.commitHold.isFull else { return [] }
                return [Self.event(.onboardingCommitCompleted, state: state, [
                    .attempts: .int(state.commitHold.presses),
                ])]

            case let .delegate(.completed(result)):
                // `notifications_granted` went with the notifications page, which asked for a
                // push the app had stopped sending, and is never reused. `reminders_granted` is
                // the reminders page's answer - whether it left notifications allowed, with the
                // reader's reminder set - and only where this run of the tour left that page. A
                // tour that never asked, after "It changes day to day" or in the Settings replay,
                // reports nothing, since the standing permission is not onboarding's doing -
                // the reason the retired property went.
                //
                // `acquisition_source` is where the reader said they heard about Pixfin,
                // read from the answers the source page kept, so completion can be read per
                // channel: analytics keeps no person profiles, so an answer given pages ago
                // reaches this event only by riding on it. A Settings replay reports the answer
                // its install gave, since where somebody heard about the app does not change,
                // and `is_replay` already sets the replay apart. Absent rather than blank when
                // the page never asked - a returning subscriber's path, or an install whose tour
                // never reached it - since an empty source would read as a channel of its own.
                var properties: [AnalyticsParameterId: AnalyticsValue] = [
                    .healthKitGranted: .bool(result.healthKitGranted),
                ]
                if let remindersGranted = result.remindersGranted {
                    properties[.remindersGranted] = .bool(remindersGranted)
                }
                // `location_granted` is the weather page's answer, only where this run of the
                // tour left that page, on `reminders_granted`'s rule. A location, a city or
                // anything read from the weather never rides it: none is read.
                if let locationGranted = result.locationGranted {
                    properties[.locationGranted] = .bool(locationGranted)
                }
                if let source = state.profile.source {
                    properties[.acquisitionSource] = .string(source.rawValue)
                }
                return [Self.event(.onboardingCompleted, state: state, properties)]

            default:
                return []
            }
        }
    }

    /// The returning subscriber's way out of the tour, from page one: past Apple's Health
    /// sheet, and done. No questions, no companion, no plan, and no paywall at the end, since
    /// premium passes the gate - all of that is for somebody deciding whether to pay. Their
    /// tank comes back through CloudKit, or the Tank tab opens on the theme step.
    ///
    /// **A reader whose steps are already readable skips Health as well**, and the tour ends
    /// here: that page would only confirm what the app can already see. Everyone else goes
    /// to it, since a reinstall is exactly when Health may never have been asked on this
    /// device.
    private func takeReturningPath(_ state: inout State) -> Effect<Action> {
        state.isReturningSubscriber = true
        // Taken from page one, so its wheel stops, whichever way the path goes on.
        guard !state.healthKitConnected else {
            return .merge(
                .cancel(id: CancelID.conceptCarousel),
                .send(.delegate(.completed(state.makeResult())))
            )
        }
        state.advance()
        return .cancel(id: CancelID.conceptCarousel)
    }

    /// The meet page's stage-up, which the move forward in `MeetGrowth` has just drawn: the
    /// tank's own haptic for a stage-up as it starts, the one the reader will feel when a real
    /// one lands, then the hold while the flourish plays (`MeetGrowth.stageUpHold`, the tank's
    /// stop at a line), after which the companion takes its next stage if the fill is still
    /// ahead of it.
    ///
    /// **A new hold replaces any still out**, and a drag back below a line or leaving the page
    /// cancels it (`CancelID.meetGrowth`), so a stale hold never moves a companion the reader
    /// has since dragged back, or a page they have left. The haptic is its own effect, played
    /// as the stage-up starts whatever happens to the hold after it.
    private func playMeetStageUp() -> Effect<Action> {
        .merge(
            .run { [hapticsService] _ in await hapticsService.stageAdvanced() },
            .run { [clock] send in
                try await clock.sleep(for: MeetGrowth.stageUpHold)
                await send(.meetGrowthStageUpFinished)
            }
            .cancellable(id: CancelID.meetGrowth, cancelInFlight: true)
        )
    }

    /// Asks whether an Apple Watch is paired, which the placement page's watch row waits for.
    /// Once per tour: an answer, or a question still out, is left alone.
    ///
    /// **At the meet page's Let's go, nine pages ahead of the placement page**, so the answer
    /// is in long before that page draws and its rows never shift under the reader's finger.
    /// It is also long after launch: asking activates the watch session, whose handshake stalls
    /// the main run loop when it lands in the launch window, which is why `WatchSyncFeature`
    /// defers its own. Every new reader passes this button, and neither the Settings replay nor
    /// a returning subscriber, whose paths have no placement page, ever reaches it.
    private func askWhetherAWatchIsPaired(_ state: inout State) -> Effect<Action> {
        guard state.watchPairing == .unknown else { return .none }
        state.watchPairing = .asking
        return .run { [watchSyncService] send in
            await send(.watchPairingResolved(await watchSyncService.isWatchPaired()))
        }
    }

    /// Leaves the Health page forward, which is where every way off it leads: Apple's sheet
    /// answering either way, Continue on a page already connected, the blocked state's Not
    /// now, and OK on the alert a failed request raised. The page asks for the one permission
    /// the plan cannot do without, and whatever Health says, the tour goes on. `readable` is
    /// what Health has said about steps.
    ///
    /// **On the returning subscriber's path Health is the last page**, so leaving it finishes
    /// the tour, with whatever Health answered (`healthKitEndsTheTour`).
    ///
    /// **In the Settings replay the plan page is next, and it never arrives without the week
    /// read**, so the week is read first (`openPlanPage`), and what Health said is noted in
    /// the update that moves the tour, when the read lands (`paceLoaded`).
    ///
    /// **In the Settings replay the weather page is next**, which reads whether location is
    /// allowed before it arrives (`openWeatherPage`), and what Health said is noted when that read
    /// lands (`weatherLoaded`), for the same reason.
    ///
    /// **For a new reader the walk-time page is next**, which needs nothing read, so the tour
    /// moves at once, and what Health said is noted in the same update: this page never swaps
    /// its buttons in front of the reader before it slides away, and a step back to it finds it
    /// answered - connected, or the way to the Health app - rather than asking again.
    private func leaveHealthKitPage(_ state: inout State, readable: Bool) -> Effect<Action> {
        guard !state.healthKitEndsTheTour else {
            state.isRequestingPermission = false
            state.healthKitConnected = state.healthKitConnected || readable
            return .send(.delegate(.completed(state.makeResult())))
        }
        switch OnboardingFlow.page(after: .healthKit, on: state.path) {
        case .plan:
            return openPlanPage(&state, readable: readable)
        case .weather:
            return openWeatherPage(&state, healthAnswer: readable)
        default:
            state.isRequestingPermission = false
            state.noteHealthAnswer(stepsReadable: readable)
            state.advance()
            return .none
        }
    }

    /// Forward from a page the weather page, the reminders page, the loader or the plan may
    /// follow: the walk-time page's Continue, and every way off the weather and reminders pages.
    ///
    /// **The weather page never arrives without knowing what it can offer either**, so the tour
    /// moves there when whether location is allowed has been read (`weatherLoaded`).
    ///
    /// **The reminders page never arrives without knowing what it can offer**, so the tour moves
    /// there when whether notifications are allowed has been read (`remindersLoaded`), holding
    /// the page's controls and back arrow meanwhile (`isBusy`). **The loader opens at once**, and
    /// reads the reader's week itself (`openBuildingPage`). The plan page, should it ever follow
    /// one of these pages directly, would wait for the week as it does in the Settings replay.
    /// **The rating page opens at once too**, and asks for Apple's dialog a second later
    /// (`openRatingPage`). Any other page is moved to at once, the commit page after the rating
    /// page among them: its tank starts empty, and nothing is read on the way.
    private func moveOn(_ state: inout State) -> Effect<Action> {
        switch OnboardingFlow.page(after: state.step, on: state.path) {
        case .weather:
            return openWeatherPage(&state)
        case .reminders:
            return openRemindersPage(&state)
        case .building:
            return openBuildingPage(&state)
        case .plan:
            return openPlanPage(&state, readable: state.healthKitConnected)
        case .rating:
            return openRatingPage(&state)
        default:
            state.advance()
            return .none
        }
    }

    /// Forward from a page that may be the last on the reader's path: finishes the tour there,
    /// and moves on otherwise (`moveOn`). The plan page's Continue and its Not now, the rating
    /// page's Continue, and the commit page's Let's go.
    ///
    /// **The path decides, never the page.** The plan is the Settings replay's last page and a
    /// new reader's page before the rating page, the rating page leads on to the commit page, and
    /// the commit page is a new reader's last - so the replay still ends on the plan, and a new
    /// reader's tour on whichever page is last on their path.
    private func finishOrMoveOn(_ state: inout State) -> Effect<Action> {
        guard OnboardingFlow.page(after: state.step, on: state.path) != nil else {
            return .send(.delegate(.completed(state.makeResult())))
        }
        return moveOn(&state)
    }

    /// Opens the rating page, and a second after it arrives asks for Apple's rating dialog -
    /// `AppStore.requestReview(in:)`, the only prompt App Store Guideline 5.6.1 allows.
    ///
    /// **Asked by the page arriving, never from a control**, and never waited for: the system
    /// may show nothing - at most three times a year, never if the reader turned the requests
    /// off, never in TestFlight - so the page works the same either way, and its Continue is
    /// enabled throughout.
    ///
    /// **A second**, `reviewPromptDelay`, covers the push onto the page and the star's arrival,
    /// so the page registers before the dialog covers it. **From the move, not the view's
    /// arrival** (`stepAppeared`), which is the funnel's signal and does nothing else: the move
    /// onto the loader starts its read the same way.
    ///
    /// **Once per run** (`State.reviewPromptRequested`), and **cancelled by leaving first**
    /// (`CancelID.reviewPrompt`): a reader who taps Continue inside the second, on their way to the
    /// commit page, meets no dialog.
    private func openRatingPage(_ state: inout State) -> Effect<Action> {
        state.advance()
        guard !state.reviewPromptRequested else { return .none }
        return .run { [clock, reviewPromptService] send in
            try await clock.sleep(for: Self.reviewPromptDelay)
            await reviewPromptService.requestReview()
            await send(.reviewPromptRequested)
        }
        .cancellable(id: CancelID.reviewPrompt, cancelInFlight: true)
    }

    /// Opens the building page: its rows decided for this reader (`State.planLoaderRows`), and
    /// both of its halves started together - the reader's week read from Apple Health, which the
    /// last row waits for, and the clock that ticks the rows (`runPlanLoader`).
    ///
    /// **The read is the plan's real one** (`loadPace`), the read the plan page sets its plan
    /// from: with nothing readable it asks Health nothing and answers at once, and the loader
    /// draws no Health row.
    private func openBuildingPage(_ state: inout State) -> Effect<Action> {
        let loader = PlanLoader(rows: state.planLoaderRows)
        state.planLoader = loader
        state.isLoadingPace = true
        state.advance()
        return .merge(
            loadPace(readable: state.healthKitConnected),
            runPlanLoader(rowCount: loader.rows.count)
        )
    }

    /// The building page's clock: a hold at 0, a beat for each row - each sent with that row's
    /// slow, linear fill, which the bar and the count follow - and one more once the clock is
    /// through the last row, which ticks it if the read is in (`PlanLoader`).
    private func runPlanLoader(rowCount: Int) -> Effect<Action> {
        .run { [clock] send in
            try await clock.sleep(for: PlanLoader.startHold)
            for _ in 0..<rowCount {
                await send(.planLoaderAdvanced, animation: PlanLoader.rowAnimation(rowCount: rowCount))
                try await clock.sleep(for: PlanLoader.rowDuration(rowCount: rowCount))
            }
            await send(.planLoaderAdvanced)
        }
        .cancellable(id: CancelID.planLoader, cancelInFlight: true)
    }

    /// Ticks the loader's last row once the read has landed, if the clock is already through
    /// it, and holds the page at 100% before the plan. Nothing while the clock is still counting:
    /// its own beat ticks the row then.
    private func finishPlanLoaderIfReady(_ state: inout State) -> Effect<Action> {
        guard var loader = state.planLoader, !loader.isFinished else { return .none }
        loader.readLanded()
        state.planLoader = loader
        return loader.isFinished ? holdThePlanLoader() : .none
    }

    /// The loader's hold at 100%, every row ticked, before the plan page: long enough to see it
    /// done, and for VoiceOver to say the plan is ready.
    private func holdThePlanLoader() -> Effect<Action> {
        .run { [clock] send in
            try await clock.sleep(for: PlanLoader.finishHold)
            await send(.planLoaderFinished)
        }
    }

    /// Reads whether location is allowed, for the weather page. The tour moves onto the page when
    /// the answer comes back (`weatherLoaded`), so it arrives offering what it can do: the system
    /// prompt, a Continue past an answer already given, or Pixfin's Settings page - never a
    /// Continue that would ask iOS for a prompt it will not show again.
    ///
    /// `healthAnswer` is what Health said, when the move starts from the Health page in the
    /// Settings replay, carried to the update that lands the move.
    private func openWeatherPage(_ state: inout State, healthAnswer: Bool? = nil) -> Effect<Action> {
        state.isLoadingLocation = true
        return .run { [locationService] send in
            await send(.weatherLoaded(await locationService.authorizationStatus(), stepsReadable: healthAnswer))
        }
    }

    /// Leaves the weather page forward, which is where every way off it leads but a decline in
    /// the prompt: allowed in the prompt, before the page or in Settings, Not now, and a request
    /// that could not be made. `granted` is whether location is allowed now.
    private func leaveWeatherPage(_ state: inout State, granted: Bool) -> Effect<Action> {
        state.locationGranted = granted
        return moveOn(&state)
    }

    /// Reads whether notifications are allowed, for the reminders page. The tour moves onto the
    /// page when the answer comes back (`remindersLoaded`), so it arrives offering what it can
    /// do: Apple's prompt, the reminder set at once, or Pixfin's notification settings - never a
    /// Continue that would ask iOS for a prompt it will not show again.
    ///
    /// **Read afresh on every way to the page**, and a Settings visit the page sent the reader on
    /// earlier is forgotten, since only a return to the page that sent them may lead on.
    private func openRemindersPage(_ state: inout State) -> Effect<Action> {
        state.isLoadingNotifications = true
        state.awaitsNotificationSettings = false
        // Today's steps for the page's picture of a reminder, only where steps are readable: a
        // denied read answers zero, which would draw a stand-in as the reader's own count.
        let readsToday = state.healthKitConnected
        let startOfToday = Calendar.current.startOfDay(for: now)
        return .run { [notificationsService, healthKitService] send in
            let todaySteps: Int? = readsToday
                ? try? await healthKitService.cumulativeSteps(since: startOfToday)
                : nil
            await send(.remindersLoaded(await notificationsService.authorizationStatus(), todaySteps: todaySteps))
        }
    }

    /// Leaves the reminders page forward, which is where every way off it leads: Apple's prompt
    /// answering either way or failing, Continue with notifications already allowed, Not now, and
    /// the return from Settings. `granted` is whether notifications are allowed now, and with
    /// them the reader's walk reminder is set (`setTourReminder`) before the tour moves on.
    private func leaveRemindersPage(_ state: inout State, granted: Bool) -> Effect<Action> {
        state.remindersGranted = granted
        let reminder = granted ? setTourReminder(&state) : .none
        return .merge(reminder, moveOn(&state))
    }

    /// Sets the reader's walk reminder at the time the walk-time page kept, in the schedule the
    /// reminders sheet keeps, and queues the schedule through `WalkRemindersFeature.schedule`, the
    /// one function that queues a reminder: named for the companion, and stating the plan's daily
    /// goal (`reminderGoal`), the number the plan page is about to show. The week has not been
    /// read yet, so that goal comes from the answers; the read after this page queues it again
    /// if the week moves it (`paceLoaded`), and the tank re-queues with its own reading once it
    /// runs.
    ///
    /// **Enabled, under the tour's own id** (`tourReminderID`): a tour run again moves the
    /// reminder it set rather than adding a second.
    ///
    /// **A failure to queue is left alone**, as the tank leaves its own: the reminder is in the
    /// schedule, and the next launch queues it again.
    private func setTourReminder(_ state: inout State) -> Effect<Action> {
        guard let time = state.keptWalkTimeOfDay else { return .none }
        state.$reminderSchedule.withLock {
            $0 = Self.schedule($0, withTourReminderAt: time.hour, time.minute)
        }
        return queueTourReminders(state: state)
    }

    /// Queues the schedule the tour's reminder is in, saying what it would say now: the
    /// companion's name, and the goal `reminderGoal` gives.
    private func queueTourReminders(state: State) -> Effect<Action> {
        let reminders = state.reminderSchedule
        let goal = state.reminderGoal
        let companion = state.reminderCompanion
        let now = self.now
        return .run { [notificationsService] _ in
            try? await WalkRemindersFeature.schedule(
                reminders,
                goal: goal,
                companion: companion,
                now: now,
                using: notificationsService
            )
        }
    }

    /// Reads the reader's week for the plan page, where no loader comes before it - the
    /// Settings replay, from its Health page. The tour moves onto the page when the read comes
    /// back (`paceLoaded`), so the page never arrives on a plan from the answers and then trades
    /// it for the week's under the reader.
    private func openPlanPage(_ state: inout State, readable: Bool) -> Effect<Action> {
        state.isLoadingPace = true
        return loadPace(readable: readable)
    }

    /// Reads the week before today and projects it onto the tank the reader starts
    /// next, exactly as the paywall's walk page does, so the two cannot disagree.
    ///
    /// **Always an effect, even with nothing to read**, so every way onto the plan page - the
    /// loader's last row among them - arrives the same way, through `paceLoaded`. With no steps
    /// readable there is nothing to read - a denied read returns zeros - so it answers `nil`
    /// without asking Health.
    private func loadPace(readable: Bool) -> Effect<Action> {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: lifetimeTanksStarted + 1)
        let window = StepPace.window(endingBefore: now, calendar: .current)
        return .run { [healthKitService] send in
            guard
                readable,
                let days = try? await healthKitService.dailySteps(from: window.from, to: window.to)
            else {
                await send(.paceLoaded(stepsReadable: readable, pace: nil))
                return
            }
            await send(.paceLoaded(
                stepsReadable: true,
                pace: StepPace(dailyCounts: days, stepsBudget: stepsBudget)
            ))
        }
    }
}

extension OnboardingFeature.Step {

    /// Stable, snake_case identifier used as the `step` parameter on
    /// `onboarding_*` analytics events. Keep these strings stable across
    /// releases so funnel queries remain comparable over time.
    ///
    /// `depth`, `notifications` and `surface` are retired with the pages they named, and
    /// never reused: rows that carry them describe pages that no longer exist. `surface` was
    /// the widget page, which the placement page replaced at the same place in the tour.
    /// `reminders` asks for the permission `notifications` did, under a name of its own: that
    /// page asked for a push the app had stopped sending, and this one for the walk reminder the
    /// reader has just set, later in the tour.
    ///
    /// `plan` is the page after the loader, which rows from 3.0.0's development builds name `pace`:
    /// the same place in the tour and the same ask when no steps come back, rebuilt around the
    /// plan. `pace` is never reused for another page, so a query across the rename reads the two
    /// as one. `rating` follows it on a new reader's path, and `commit` follows `rating`.
    var analyticsName: String {
        switch self {
        case .concept:         "concept"
        case .companion:       "companion"
        case .naming:          "naming"
        case .meet:            "meet"
        case .companionShare:  "companion_share"
        case .goal:            "goal"
        case .activity:        "activity"
        case .obstacles:       "obstacles"
        case .howItHelps:      "how_it_helps"
        case .otherApps:       "other_apps"
        case .otherAppsReason: "other_apps_reason"
        case .different:       "different"
        case .source:          "source"
        case .placement:       "placement"
        case .healthKit:       "health_kit"
        case .walkTime:        "walk_time"
        case .weather:         "weather"
        case .reminders:       "reminders"
        case .building:        "building"
        case .plan:            "plan"
        case .rating:          "rating"
        case .commit:          "commit"
        }
    }

    /// The page's name in accessibility ids: the analytics name, hyphenated
    /// (`onboarding.health-kit`).
    var accessibilityName: String {
        analyticsName.kebabCased
    }

    /// Where the page sits in the tour, which is the order `Step` declares its pages in.
    /// What an arrival's `direction` compares.
    var tourIndex: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

extension OnboardingFeature {

    static let errorTitle = TextState("Onboarding.Error.Title", bundle: .module)
    static let healthKitErrorMessage = TextState("Onboarding.Error.HealthKit", bundle: .module)

    /// How long after the rating page arrives Apple's rating dialog is asked for: the push onto
    /// the page (`OnboardingScreenContent.moveDuration`) and the star popping in after it, so the
    /// page registers before the dialog covers it.
    static let reviewPromptDelay: Duration = .seconds(1)

    /// The id of the walk reminder the tour sets, the same on every run.
    ///
    /// **Fixed, so a tour run twice sets one reminder.** A tour relaunched before it finished
    /// walks its pages again with the answers kept, and the reminders page's Continue sets the
    /// reminder again - at the same time, or at the one the walk-time page kept this time. Under
    /// a fresh id each run would leave a reminder for every run, some at a time the reader has
    /// since taken back; under this one the second run moves the first run's reminder.
    ///
    /// **Once set it is the reader's**, like every reminder in the schedule: the reminders sheet
    /// on the tank changes, switches off and deletes it by this id like any other, and nothing
    /// but the tour ever sets it again.
    static let tourReminderID = UUID(uuidString: "DAF5B4CE-05F8-45D1-AABC-0693F8A25149")!

    /// Whether the tour saved an enabled reminder for this time. Callers also check system
    /// notification authorization before displaying it as active.
    public static func hasScheduledTourReminder(at time: OnboardingProfile.WalkTime) -> Bool {
        guard let hour = time.hour, let minute = time.minute else { return false }
        @SharedReader(.fileStorage(URL.walkReminders)) var schedule: [WalkReminder] = []
        return schedule.contains {
            $0.id == tourReminderID && $0.isEnabled && $0.hour == hour && $0.minute == minute
        }
    }

    /// `reminders` with the tour's reminder at `hour`:`minute` and switched on: the reminder set
    /// on an earlier run moved there, where it sat in the schedule, or a new one at the end.
    /// Every other reminder is left as it is.
    static func schedule(_ reminders: [WalkReminder], withTourReminderAt hour: Int, _ minute: Int) -> [WalkReminder] {
        let reminder = WalkReminder(id: tourReminderID, hour: hour, minute: minute, isEnabled: true)
        guard let index = reminders.firstIndex(where: { $0.id == tourReminderID }) else {
            return reminders + [reminder]
        }
        var schedule = reminders
        schedule[index] = reminder
        return schedule
    }

    /// Why a notification request threw, for `onboarding_reminders_resolved`: the error's domain
    /// and number (`unerrordomain_1`), never its text, which is localized and unbounded. The
    /// shape the Health page's failures take for an error from outside HealthKit.
    static func notificationFailureCode(for error: any Error) -> String {
        let error = error as NSError
        return HealthAuthorizationFailure.unknown(domain: error.domain, code: error.code).analyticsCode
    }

    /// Why a location request threw, for `onboarding_location_resolved`: `services_disabled` when
    /// Location Services are off for the whole device, and otherwise the error's domain and
    /// number, the reminders page's shape. Never the error's text.
    static func locationFailureCode(for error: any Error) -> String {
        if let error = error as? LocationServiceError, error == .servicesDisabled { return "services_disabled" }
        return notificationFailureCode(for: error)
    }

    /// What the reducer learns of the commit page's tank: the hold button going down and coming
    /// up, and the tank filling. **The water itself is the page's** (`OnboardingCommitWater`): it
    /// rises while the button is held, drains twice as fast when it is let go, and says when it
    /// has reached the top - the only moment here that decides anything.
    ///
    /// **The reducer counts the presses, plays the payoff once the tank is full, and refuses
    /// Let's go before then.** `isHolding` is kept so that one press reported twice - the button
    /// coming up and the app leaving the foreground together, say - is one press and one release.
    ///
    /// **Nothing resets it on the way back to the page**, since there is no way back: the page has
    /// no back arrow, and its Let's go finishes the tour.
    public struct CommitHold: Hashable, Sendable {

        /// How many times the hold button has gone down, the press that filled the tank included:
        /// `onboarding_commit_completed`'s `attempts`. Nought for a tank filled through the button's
        /// default action alone, which is not a press.
        var presses = 0
        /// Whether the hold button is down.
        var isHolding = false
        /// Whether the tank is full. From then on the page says "Let's go!" and its pinned bar
        /// draws Let's go in the hold button's place.
        var isFull = false
    }

    /// The meet page's companion growing up as the reader drags the tank's steps bar under
    /// it: the tank's growth, with the reader's hand on the bar instead of steps.
    ///
    /// **The finger's position is the bar's, not this.** The bar reports the growth segment
    /// under the finger only when it changes (`meetGrowthSegmentReached`), which is the stage
    /// the fill has reached - `targetStage`. What is here is where the companion is drawn
    /// (`drawnStage`) and the walk between the two.
    ///
    /// **Forward, a stage at a time.** The companion chases the fill: each stage forward plays
    /// the tank's stage-up, holds for it (`stageUpHold`), and only then does the
    /// stage after it start, until the companion matches the fill. A fast swipe to the end
    /// plays every stage in turn - the tank's own rule that its bar stops at every stage it
    /// bought. The fill follows the finger; only the creature waits.
    ///
    /// **Back, at once.** Dragging back below a line draws the earlier stage straight away,
    /// with no flourish and no haptic, and a stage-up still playing gives way.
    ///
    /// **One visit's worth.** Nothing here is kept - the tank the purchase starts still starts
    /// at no steps - and every arrival at the page starts it afresh (`State.move(to:_:)`), as
    /// the bar's fill starts afresh with the page's view.
    ///
    /// Public only because an action carries its `Adjustment`; everything else in it is the
    /// module's own.
    public struct MeetGrowth: Hashable, Sendable {

        /// How long the companion holds a stage it has just reached before it takes the next:
        /// as long as the tank's bar stops at a line, which is the stage-up at the tank's own
        /// pace plus the margin the tank's reducer holds past it, because the scene starts the
        /// flourish a frame after the state that asks for it. The one a reader's creature will
        /// give them, so it is read off the tank rather than written down, and a longer stage-up
        /// cannot have the next one start under it.
        static let stageUpHold: Duration = StageTransition.duration

        /// The stage the bar's fill has reached: the tank's stage for the steps at the fill.
        var targetStage = 0
        /// The stage the companion is drawn at, which chases `targetStage`.
        var drawnStage = 0
        /// True from a stage forward until its stage-up has played and the hold after it is
        /// over: the next stage waits for it.
        var isGrowing = false
        /// Whether the bar has been dragged, or swiped under VoiceOver, on this visit. The line
        /// under the bar invites a drag until then and names the companion's stage after, and
        /// the thumb stops nudging.
        var hasDragged = false
        /// Whether the companion has taken its last stage on this visit, so its growing up is
        /// counted once however often the reader drags it back and up again.
        var hasGrownUp = false

        /// VoiceOver's swipe on the bar: one stage line up, or one down.
        public enum Adjustment: Hashable, Sendable {
            case increment
            case decrement

            /// Which way the fill moves, in stages.
            var step: Int {
                switch self {
                case .increment: 1
                case .decrement: -1
                }
            }
        }

        /// What a change to the growth does to the companion, which the reducer answers with
        /// an effect: nothing, a stage-up to play, or a stage-up still playing to call off.
        enum Move: Hashable, Sendable {
            /// It stays at the stage it is drawn at.
            case stays
            /// On to the next stage, with the tank's stage-up.
            case forward
            /// Back to the fill's stage, at once.
            case back
        }

        /// Aims the companion at `stage`, clamped to a ladder ending at `lastStage`. Behind
        /// the drawn stage it swaps back at once; ahead of it, it steps forward now if no
        /// stage-up is playing, and when that one's hold ends if one is.
        mutating func aim(at stage: Int, lastStage: Int) -> Move {
            targetStage = min(max(0, stage), max(0, lastStage))
            if targetStage < drawnStage {
                drawnStage = targetStage
                isGrowing = false
                return .back
            }
            guard !isGrowing else { return .stays }
            return stepForward(lastStage: lastStage)
        }

        /// The stage-up playing has finished and its hold is over: on to the next stage, if
        /// the fill is still ahead.
        mutating func finishStageUp(lastStage: Int) -> Move {
            guard isGrowing else { return .stays }
            isGrowing = false
            return stepForward(lastStage: lastStage)
        }

        private mutating func stepForward(lastStage: Int) -> Move {
            guard drawnStage < targetStage else { return .stays }
            drawnStage += 1
            isGrowing = true
            if drawnStage == lastStage { hasGrownUp = true }
            return .forward
        }
    }

    /// What a meet-page growth action does, worked out on a copy of the growth: the growth
    /// after it and the move it makes. `nil` for an action that changes nothing there - any
    /// other action, one arriving off the page, or a page with no companion kept, which draws
    /// no bar.
    ///
    /// **The reducer applies it and the analytics map reads it**, so the two cannot disagree
    /// about when the reader first dragged or when the companion grew up.
    static func meetGrowthChange(for action: Action, in state: State) -> (growth: MeetGrowth, move: MeetGrowth.Move)? {
        guard state.step == .meet, let species = state.keptCompanion else { return nil }
        let lastStage = species.stageCount - 1
        var growth = state.meetGrowth
        let move: MeetGrowth.Move
        switch action {
        case .meetGrowthDragBegan:
            growth.hasDragged = true
            move = .stays
        case let .meetGrowthSegmentReached(segment):
            move = growth.aim(at: segment, lastStage: lastStage)
        case let .meetGrowthAdjusted(adjustment):
            growth.hasDragged = true
            move = growth.aim(at: growth.targetStage + adjustment.step, lastStage: lastStage)
        case .meetGrowthStageUpFinished:
            move = growth.finishStageUp(lastStage: lastStage)
        default:
            return nil
        }
        return (growth, move)
    }
}

extension OnboardingFeature.State {

    init(startingOn step: OnboardingFeature.Step) {
        self.init()
        self.step = step
    }

    #if DEBUG
    /// A first-run tour opened on the page named `page` - its name in accessibility ids,
    /// `different` or `other-apps-reason` - rather than on its first, for an App Store
    /// screenshot of a page deep in the tour (`UITestLaunchValue.onboardingPage`). What the page
    /// shows comes from the answers already in the profile, which the screenshot's seed writes
    /// before the store is built. `nil` for a name no page has.
    public init?(openingOn page: String) {
        guard let step = OnboardingFeature.Step.allCases.first(where: { $0.accessibilityName == page }) else {
            return nil
        }
        self.init(startingOn: step)
    }
    #endif

    /// The pages this reader walks, in order (`OnboardingFlow.path`), which the answers kept
    /// so far decide as well: a page shown only after an answer joins once it is kept.
    var path: [OnboardingFeature.Step] {
        OnboardingFlow.path(
            isReplay: showsCloseButton,
            isReturningSubscriber: isReturningSubscriber,
            answers: profile,
            includesCompanionShare: companionIntroduction != nil
        )
    }

    /// Whether leaving the Health page finishes the tour: on a path with nothing after it,
    /// which is the returning subscriber's.
    var healthKitEndsTheTour: Bool {
        OnboardingFlow.page(after: .healthKit, on: path) == nil
    }

    /// Show Skip ahead under page one's Get started once StoreKit has confirmed premium.
    /// The Settings replay omits it because that reader is already past the gate.
    var canSkipAhead: Bool {
        !showsCloseButton && entitlement.isPremium
    }

    /// While one of Apple's sheets is up - Health's, the location prompt or the notification
    /// prompt - or a read that leads on is out: whether location or notifications are allowed, or
    /// the reader's week. Each leads on by
    /// itself - a sheet off its page, a read onto the page it is for, the week's read on the
    /// loader through its last row - so the back arrow waits them out, and the button that
    /// started one shows a spinner: the Health page's, or the walk-time or reminders page's
    /// Continue.
    var isBusy: Bool {
        isRequestingPermission || isLoadingPace || isLoadingNotifications || isRequestingNotifications
            || isLoadingLocation || isRequestingLocation
    }

    /// The rows the building page's loader ticks for this reader
    /// (`PlanLoader.rows(stepsReadable:reminderSet:)`): the Health row with steps readable, and
    /// the reminder row when the reminders page set one in this run of the tour - allowed, with
    /// a time kept to set it at.
    var planLoaderRows: [OnboardingFeature.PlanLoader.Row] {
        OnboardingFeature.PlanLoader.rows(
            stepsReadable: healthKitConnected,
            reminderSet: remindersGranted == true && keptWalkTimeOfDay != nil
        )
    }

    /// The time of day the walk-time page kept: what the reminders page promises the reminder at,
    /// and what a reminder it sets fires at. `nil` before one is kept, and after "It changes day
    /// to day", when the reminders page is off the reader's path.
    var keptWalkTimeOfDay: (hour: Int, minute: Int)? {
        profile.walkTime?.timeOfDay
    }

    /// Notes what Health has said about steps, in the update that moves the tour off the Health
    /// page or onto the plan page: readable is a connection, and anything else, once Health has
    /// been asked, is the blocked state - so a return to the Health page offers the Health app
    /// rather than a request that would come straight back without a sheet.
    ///
    /// **A connection is never undone here.** A grant the reader made in this session stays
    /// made, whatever a later answer says.
    mutating func noteHealthAnswer(stepsReadable: Bool) {
        if stepsReadable {
            healthKitConnected = true
            healthKitAccessBlocked = false
        } else if !healthKitConnected {
            healthKitAccessBlocked = true
        }
    }

    /// The walk-time page's answer as its rows show it: the part of the day chosen, and none
    /// before one is. The time with it is drawn by the chosen row's picker instead.
    var walkTimeSelection: OnboardingSelection<OnboardingProfile.WalkTime.Option> {
        OnboardingSelection(walkTime?.option)
    }

    /// Changes an answer the page holds - `change` applied to the one at `answer` - and hops the
    /// companion's disc (`companionNudge`) when the answer comes out different on a page that
    /// draws the disc (`OnboardingFlow.showsCompanionBadge`).
    ///
    /// **Every question's rows go through it**, the walk-time page's picker too, so the disc
    /// answers every change and nothing else: the chosen row of a question taking one answer,
    /// tapped again, is no change, and neither is the picker settling on the time it already
    /// held. The placement page's rows go through it as well, and move nothing, since that page
    /// draws no disc.
    mutating func changeAnswer<Answer: Equatable>(
        _ answer: WritableKeyPath<Self, Answer>,
        _ change: (inout Answer) -> Void
    ) {
        let before = self[keyPath: answer]
        change(&self[keyPath: answer])
        guard self[keyPath: answer] != before, OnboardingFlow.showsCompanionBadge(on: step) else { return }
        companionNudge += 1
    }

    /// The companion the shell's top band draws its disc of: the one the tour kept
    /// (`keptCompanion`), on a page that draws the disc (`OnboardingFlow.showsCompanionBadge`).
    /// `nil` on every other page, and before a companion is kept: a question page reached without
    /// one draws no disc, which the tour never does - the companion page's Continue waits for one.
    var badgeCompanion: Species? {
        OnboardingFlow.showsCompanionBadge(on: step) ? keptCompanion : nil
    }

    /// Moves to `step`, noting which way the move went for the page transition.
    ///
    /// Every move goes through this rather than writing `step` directly: a move that did
    /// not set the direction would slide its pages the way the last move went.
    ///
    /// **An arrival at the meet page starts its growth afresh**: an empty bar, the companion at
    /// its first stage, and the line inviting a drag. The page's view is new on every arrival,
    /// and so is its bar's fill, so the growth has to be too. It is left alone on the way out,
    /// so the page slides away looking as the reader left it.
    ///
    /// **An arrival at page one starts its wheel afresh** on the tank, for the same reason: the
    /// page's view, and the turning it starts, are new on every arrival. It is left alone on
    /// the way out too, so the phone the reader last saw is the one that slides away.
    mutating func move(to step: OnboardingFeature.Step, _ direction: OnboardingFeature.Direction) {
        moveDirection = direction
        if step == .meet { meetGrowth = OnboardingFeature.MeetGrowth() }
        if step == .concept {
            conceptTurns = 0
            conceptSlidesSeen = [.tank]
        }
        self.step = step
    }

    /// The slide on page one's phone.
    var conceptSlide: OnboardingConceptSlide {
        OnboardingConceptSlide(turns: conceptTurns)
    }

    /// Turns page one's wheel `by` slides, forward or back, and notes the slide it lands on as
    /// seen.
    mutating func turnConcept(by turns: Int) {
        conceptTurns += turns
        conceptSlidesSeen.insert(conceptSlide)
    }

    /// Forward to the page after this one on the reader's path. Nothing on the last page.
    mutating func advance() {
        guard let next = OnboardingFlow.page(after: step, on: path) else { return }
        move(to: next, .forward)
    }

    /// Back to the page before this one on the reader's path. Nothing on the first page.
    mutating func goBack() {
        guard let previous = OnboardingFlow.page(before: step, on: path) else { return }
        move(to: previous, .back)
    }

    /// The name the naming page's Continue keeps: the field's text made into something a
    /// creature name is allowed to be - no newline, at most 32 characters - and trimmed.
    /// `nil` while that leaves nothing, which is what keeps Continue disabled.
    ///
    /// Made here rather than trusted from the field, because the field's own shortening
    /// lands a turn after the write (`enforceNameLimit`) and a paste followed straight away
    /// by Continue can outrun it. Shortened first, then trimmed, so what is kept is what the
    /// field was showing rather than a longer string trimmed down to the cap.
    var committedCompanionName: String? {
        let name = Tank.sanitizedCompanionName(companionName).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// The companion as the tour kept it: the creature the companion page's Continue wrote
    /// to the answers, read back through the carousel, whose water is the backdrop's. What
    /// the pages after the naming page draw. `nil` before a companion is kept.
    ///
    /// **Read from the answers rather than from `companion`**, which holds whatever the
    /// companion page last had tapped. The two agree on every page after it, since only
    /// Continue leads on; the answers are what the purchase starts the tank from, so they are
    /// what the creature follows.
    var keptCompanion: Species? {
        profile.companionSpeciesID.flatMap { CreatureCarouselRoster.species(id: $0) }
    }

    /// The water the tour draws behind its pages (`OnboardingBackdrop`), `nil` for Still Water:
    /// the chosen companion's. So it changes with each tank tapped on the companion page, and
    /// page one shows the same water if the reader goes back to it, since the choice is still
    /// theirs to keep there.
    ///
    /// **The kept water wherever the choice is the kept one**, which is every page after the
    /// companion page: the answers' (`OnboardingProfile.companionJourneyID`), the water the tank
    /// the purchase starts swims in, even if a later release draws that creature's carousel tank
    /// in another. A choice not kept yet takes its carousel tank's water, and Continue keeps that
    /// same water, so the move on to naming the creature changes nothing behind it.
    var backdropJourneyID: String? {
        guard let companion, companion.id != profile.companionSpeciesID else {
            return profile.companionJourneyID
        }
        return CreatureCarouselRoster.journeyID(of: companion.id)
    }

    /// The name the naming page's Continue kept, trimmed: the name the pages after it say.
    /// `nil` before one is kept, which those pages meet with copy that says "your
    /// companion" instead.
    ///
    /// **The answers', not the field's**: the field keeps what the reader typed, spaces and
    /// all, where the answers keep the name made from it.
    var keptCompanionName: String? {
        profile.companionName.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The goal the reader's walk reminder states: the one the tank last read, or before it has
    /// read any - every first run - the plan's own daily goal, the number the plan page shows,
    /// from the reader's week once it is read and from their answers until then.
    var reminderGoal: Int {
        @Shared(.dailyWalkGoal) var dailyWalkGoal: Int
        return dailyWalkGoal > 0 ? dailyWalkGoal : plan.dailyGoal
    }

    /// The creature the reader's walk reminder speaks for: the companion the tour kept, under
    /// the name it kept or the one its species suggests. `nil` before a companion is kept. No tank runs
    /// yet, so there is no next stage to state; the tank re-queues the reminder with one once
    /// the purchase starts it.
    var reminderCompanion: WalkReminderCompanion? {
        guard let species = keptCompanion else { return nil }
        return WalkReminderCompanion(name: keptCompanionName ?? species.defaultCompanionName, species: species)
    }

    /// The companion's name on a page the Settings replay shares with the tour: the Health
    /// page and the plan page. On a first launch it is `keptCompanionName`. In the replay it
    /// is the running tank's creature's, since the replay keeps no answers of its own. `nil`
    /// for the page's no-name copy.
    ///
    /// **The running tank's, not the answers', in the replay.** The answers are this install's
    /// first tour, which may be months and several creatures ago, and the Health page promises
    /// to grow the creature it names. A finished tank's creature has grown up already, so a
    /// replay with no tank running takes the no-name copy too.
    var readersCompanionName: String? {
        guard showsCloseButton else { return keptCompanionName }
        guard let tank = currentTank, !tank.isCompleted else { return nil }
        let name = tank.companionName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// The obstacles the obstacles page's Continue kept, in that page's order: what the
    /// how-it-helps page answers, a card each. Empty before they are kept, when that page is
    /// off the reader's path (`OnboardingFlow.isOnPath`).
    ///
    /// **The answers', not `obstacles`**, which holds whatever the obstacles page last had
    /// ticked: `keptCompanion`'s rule. **In the page's order however they were ticked**, the
    /// order the question reports them in, so a reader meets their answers in the order they
    /// saw them asked.
    var keptObstacles: [OnboardingProfile.Obstacle] {
        let kept = profile.obstacles ?? []
        return OnboardingProfile.Obstacle.allCases.filter(kept.contains)
    }

    /// The reasons the other-apps-reason page's Continue kept, in that page's order, while the
    /// yes that asked for them stands: what the different page leads with. Empty after a no, or
    /// before either is kept, when that page shows its first three instead.
    ///
    /// **Only while the kept answer is yes.** Each page writes only its own field, so a reader
    /// who gave reasons, went back and answered no keeps them in the answers, off the path. Read
    /// without the yes, they would lead the page for a reader who has just said they never used
    /// another app.
    var keptOtherAppsReasons: [OnboardingProfile.OtherAppsReason] {
        guard profile.triedOtherApps == .yes else { return [] }
        let kept = profile.otherAppsReasons ?? []
        return OnboardingProfile.OtherAppsReason.allCases.filter(kept.contains)
    }

    /// The rows the placement page draws, in its order: every place, less the Apple Watch
    /// unless one is paired. Offering a watch to somebody without one would promise them a
    /// how-to for a device they cannot use.
    var placementOptions: [OnboardingProfile.Placement] {
        OnboardingProfile.Placement.allCases.filter { $0 != .watch || watchPairing == .paired }
    }

    /// The places ticked on the placement page, among the rows it draws: what the page shows
    /// ticked, what enables its Continue, and what that Continue keeps and reports. A watch
    /// ticked on an earlier run of the tour, with no watch paired now, is not among them.
    var offeredPlacements: OnboardingSelection<OnboardingProfile.Placement> {
        placements.restricted(to: placementOptions)
    }

    func makeResult() -> OnboardingFeature.OnboardingResult {
        OnboardingFeature.OnboardingResult(
            healthKitGranted: healthKitConnected,
            remindersGranted: remindersGranted,
            locationGranted: locationGranted
        )
    }
}

extension LocationAuthorization {

    /// Denied or restricted: answers iOS will not ask about again, where the weather page offers
    /// Pixfin's Settings page and Not now in place of its Continue.
    var isDeclined: Bool {
        self == .denied || self == .restricted
    }
}

// MARK: - View

public struct OnboardingView: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Observed here and threaded down as a value - into the backdrop (so the ambient
    /// particle layer honors Reduce Motion) and into the move between pages (a push
    /// becomes a cross-fade). Render-side only, so there's no reducer surface for it.
    /// Passed rather than read again downstream because `accessibilityReduceMotion` is a
    /// read-only environment value snapshot tests can't override - the suite renders
    /// ``OnboardingScreenContent`` directly with `true` to still the water.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<OnboardingFeature>) {
        self.store = store
    }

    public var body: some View {
        // Replayed from Settings → wrap in a NavigationStack so the standard toolbar close (X)
        // renders, above the shell's own top band. First-launch onboarding gates app entry,
        // so it stays the bare shell with no escape hatch.
        if store.showsCloseButton {
            NavigationStack {
                OnboardingScreenContent(store: store, reduceMotion: reduceMotion)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(role: .close) {
                                store.send(.closeTapped)
                            }
                            .accessibilityIdentifier(AccessibilityID.Onboarding.close)
                        }
                    }
            }
            // Replay sheet on iPad: full-page card. The first-launch root is the
            // full-screen shell (the `else` branch), where this has no effect.
            .presentationSizing(.page)
        } else {
            OnboardingScreenContent(store: store, reduceMotion: reduceMotion)
        }
    }
}

// MARK: - Step subviews

/// The Health page: a glyph, and what the steps are for - "Let Pip see your steps", in the
/// companion's name. Its controls - the request, or the confirmation, or the way to the
/// Health app - are in the shell's pinned bar below the page (`OnboardingStepControls`),
/// where they draw whatever Health has already answered, so a reader who comes back to this
/// page never meets a second request.
///
/// **The name is the reader's companion's** (`State.readersCompanionName`), and without one
/// the page says what it said before the tour had a companion to name: "Connect Health", and
/// "your creature". Apple's own sheet after it cannot say the name either way: its purpose
/// string is fixed in the app's Info.plist.
///
/// **On an iPad it says where the steps come from.** An iPad has no step counter, so a reader
/// on one gets steps only from an iPhone or Apple Watch on the same Apple Account, synced
/// through Health. Said here, before the request, rather than only on the plan page after it,
/// so the reader knows what Allow will and will not bring.
///
/// **It scrolls only when it must**, the meet page's rule: its copy carries a name of up to
/// 32 characters, twice, which a larger text size can push past the page.
struct OnboardingHealthKitScreen: View {

    /// The name to say, or `nil` for the page's no-name copy.
    let name: String?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// Forces the iPad line in snapshots. `nil` reads the real device, which is what ships.
    var forcedIsPad: Bool? = nil

    var body: some View {
        ViewThatFits(in: .vertical) {
            page
            ScrollView {
                page
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var page: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "heart.fill")
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.pink)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                title
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    // The forward button's margin, as the pitch and meet pages' headlines
                    // keep: a long name would otherwise run the title edge to edge.
                    .padding(.horizontal, OnboardingPitchArt.Metrics.horizontalMargin)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .healthKit)

                subtitle
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                if isPad {
                    padNote
                        .padding(.horizontal, 32)
                        .padding(.top, 8)
                }
            }

            Spacer()
        }
    }

    /// The iPad line, on a clear glass card drawn as the "how it helps" cards are
    /// (`OnboardingHowItHelpsCard`): the icon in the question rows' disc, the words semibold
    /// and at full brightness. The card sets it apart from the subtitle by shape and weight
    /// rather than by colour, since an accent colour's contrast rises and falls with the water
    /// behind it. Capped in width so it reads as a note, not a banner, on the widest iPad.
    private var padNote: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 12) {
            Image(systemName: "ipad")
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 40, height: 40)
                .background(Circle().fill(.quaternary))
                .accessibilityHidden(true)

            Text("Onboarding.HealthKit.Pad", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sceneOverlayForegroundStyle()
        .padding(16)
        .frame(maxWidth: 560)
        .glassSurface(in: shape, clear: true)
        .overlay {
            shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .accessibilityElement(children: .combine)
    }

    /// The iPad line's device check, read here rather than threaded through state because it is
    /// a device constant, as the plan page's is.
    private var isPad: Bool {
        if let forcedIsPad { return forcedIsPad }
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad
        #else
        return false
        #endif
    }

    /// "Let Pip see your steps", or "Connect Health" with no name. The name is the reader's own
    /// text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.HealthKit.Title.NoName", bundle: .module) }
        return Text("Onboarding.HealthKit.Title \(name)", bundle: .module)
    }

    /// What the steps are for: the step plan, and growing the companion it names.
    private var subtitle: Text {
        guard let name else { return Text("Onboarding.HealthKit.Subtitle.NoName", bundle: .module) }
        return Text("Onboarding.HealthKit.Subtitle \(name)", bundle: .module)
    }
}
