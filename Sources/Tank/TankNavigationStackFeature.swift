import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import Morph
// For `PaywallEntryPoint` — this feature never builds a paywall itself, but it
// is the hard gate, so it names the moment the door closed when asking Tank to
// present.
import Paywall
// For `Species.defaultCompanionName`, the name a tank started from the paywall's
// choice is given when nobody named it, and `WidgetGuide`, the how-to that purchase
// owes the tank when the tour asked where the companion should live.
import SharedUI
import SwiftUI
// For the water the tour's reader waits in between the tour and their companion's
// tank (`TourHandOffBackdrop`).
import TankBackground
import ThemePicker

/// Owns the Home tab's navigation stack. The path hosts the new-tank flow as
/// four separate pushed destinations — `ThemePickerFeature`,
/// `JourneyPickerFeature`, `SpeciesPickerFeature`, `CreatureNamingFeature` —
/// so the system back chevron handles step-to-step navigation between them
/// naturally. The other Tank surfaces (walk reminders, creature detail) stay as
/// sheet presentations on the root `TankFeature`.
///
/// **Three things are this feature's rather than Tank's, and all for the same
/// reason: `TankView` is not mounted when there is no tank.** The tab's *root*
/// is the flow's theme step in that state (`newTankRoot`), and the **hard
/// paywall's cover** is presented from here so it can appear over either root -
/// a fresh install out of onboarding has no tank, and that is the gate's single
/// most important moment. The **colour-morph sheet** is presented from here
/// too, since the naming step opens it with no tank running as well as with one.
@Reducer
public struct TankNavigationStackFeature {

    @Reducer
    public enum Path {
        case themePicker(ThemePickerFeature)
        case journeyPicker(JourneyPickerFeature)
        case speciesPicker(SpeciesPickerFeature)
        case creatureNaming(CreatureNamingFeature)
    }

    @ObservableState
    public struct State: Equatable {
        public var path = StackState<Path.State>()
        public var tank = TankFeature.State()

        /// The theme step, mounted as the **tab's root** for anybody with no
        /// tank - which is what the Tank tab shows instead of an empty room.
        ///
        /// The tab used to open on an empty state: a hero glyph, two lines of
        /// copy and a "Create your first tank" button whose only job was to push
        /// this exact screen. That is a screen asking permission to show a
        /// screen, and the only person who ever saw it was a subscriber who had
        /// just declined the paywall's creature carousel. The tab's job with no
        /// tank is to get you one, so it now *is* the first step of getting one.
        ///
        /// **Always present rather than an optional seated on demand**, and the
        /// view picks between this and `tank` on whether a tank exists. Seating
        /// it lazily would mean reacting to `@Shared(.currentTank)` going nil,
        /// which a reducer cannot observe - it only sees actions, and nothing
        /// sends one when a tank is cleared from elsewhere. Held and reset
        /// instead, which costs one struct and can never be out of step with
        /// what the tab is showing.
        ///
        /// The same screen is *also* a `Path` element, pushed over a completed
        /// tank by "Start a new tank" so the user can back out and keep looking
        /// at the creature they finished. One reducer, two mounts - the
        /// conventions' "design the screen for both contexts and let each caller
        /// wrap it" rule, with the root getting no back chevron because a root
        /// has nothing behind it.
        public var newTankRoot = ThemePickerFeature.State()

        /// A species the user asked to raise from outside the flow: the "raise
        /// this one next" CTA on a Gallery species detail. (A creature chosen
        /// before paying - on the tour, or named in the new-tank flow and stopped at
        /// the door - does not come through here: its tank is started outright, with
        /// no flow to seed - see `startChosenTank`.)
        ///
        /// Held here - on the feature that owns the flow - rather than threaded
        /// through the theme and journey steps' delegate payloads: neither step
        /// renders a species, so both would grow a parameter that means nothing
        /// in their own vocabulary, and `ThemePicker` is a target Settings also
        /// mounts. Consumed when the species step is appended; cleared when the
        /// committed theme stops matching it, when the flow is confirmed, and
        /// when the flow is abandoned.
        var pendingPreferredSpecies: Species?

        /// Whether the launch entitlement reconcile has answered on this install.
        ///
        /// The gate needs it because `tank.entitlement` alone cannot tell a free
        /// user from a subscriber StoreKit has not answered for yet: deleting the
        /// app takes the App Group container with it, so a reinstall starts with
        /// the slice back at its `.notSubscribed` default either way. Shutting the
        /// door on that default would lock out somebody who has already paid.
        @Shared(.entitlementResolved) var entitlementResolved: Bool

        /// A gate evaluation asked for before the launch reconcile had answered,
        /// held until it does. Carries the reason it was asked for, so the
        /// paywall it eventually seats still reports the moment that shut the
        /// door rather than a generic one.
        var pendingHardGate: PaywallEntryPoint?
        /// A value snapshot of the last policy evaluation. The app reports
        /// changes, including the tab selected before it brings Tank forward.
        public private(set) var lastGateDecision: GateDecision?

        /// The tank of the companion the tour chose, owed to its reader at the tour's end.
        ///
        /// The tour no longer ends on the paywall (2026-11-20): its reader, paying or not, is
        /// let through the gate - the first two tanks are free (`PremiumGate.isFreeTankDue`) - and
        /// without this would land on the theme step and be asked to choose the creature they
        /// have just chosen and named. Owed by `evaluateHardGate(.onboardingCompleted)`, and
        /// paid by `tourHandOffDue` through `handOff(_:using:)`, the same path a purchase takes.
        ///
        /// **Also owed at a launch for a tank kept at the door** (`newTankDraft`) once a free
        /// tank is due: a reader who named their second tank while it still cost money, before
        /// it went free, is handed that creature as a purchase would have handed it
        /// (`PaywallFeature.keptTankHandOff`), and paid the same way, after the restore.
        ///
        /// **Not paid at once, because a new tank must not beat the launch restore.** A
        /// first launch may be somebody who has raised creatures before, and their tank, days
        /// active and tank count come back from CloudKit only into slices that are still
        /// empty. A tank count of two or more that comes back also ends the free tanks, so a lapsed
        /// subscriber's hand-off starts nothing and the gate decides as it would on any launch. `AppFeature` sends `tourHandOffDue` once that restore has
        /// answered, and lets the hand-off go (`forgoTourHandOff()`) if it takes too long.
        /// Until one or the other, the tab draws the companion's water in place of what the
        /// hand-off would replace (`showsTourHandOffBackdrop`).
        var tourHandOff: PaywallFeature.Outcome?

        public init() {}

        /// Whether the tour's hand-off is owed and not yet paid or forgone. See `tourHandOff`.
        public var owesTourHandOff: Bool { tourHandOff != nil }

        /// Whether the tab draws the water the tour's hand-off waits in, rather than its root.
        ///
        /// Only in place of what the hand-off would replace. With no tank that is the theme
        /// step, which would ask for the creature the reader has just chosen and announce
        /// itself doing it; with a tank the restore brought back finished, it is that tank's
        /// celebration, up for the moment before the companion's tank replaces it. A running
        /// tank the restore brings back is never replaced, so it shows at once and reports
        /// itself exactly as a restored tank does on any launch.
        var showsTourHandOffBackdrop: Bool {
            tourHandOff?.chosenSpecies != nil && Tank.allowsNewTank(currentTank: tank.currentTank)
        }

        /// Decides whether the hard paywall covers the app.
        ///
        /// The whole policy is in `PremiumGate`; this is where it is applied, and
        /// deliberately the *only* place. Nothing past it locks: a user it lets
        /// through without a subscription - one seeing out a running tank - has
        /// everything, so no other feature needs to know how they got past.
        /// Called from four moments:
        ///
        /// - **launch**, once the app screen is up (`AppFeature.onLoad`),
        /// - **the tour ending** on a fresh install (`RootFeature`),
        /// - **a CloudKit restore** seating a tank the launch evaluation could
        ///   not see yet, and
        /// - **the new-tank flow's naming confirm**, which is where grace ends.
        ///
        /// It is not called when a tank *completes*. That is the one omission
        /// that carries the product rule: a creature that matures while the user
        /// is watching keeps its celebration, and the door closes when they confirm
        /// the name of another tank - or at a later launch, once they have done that
        /// and left the paywall without buying. A launch or the tour's end with no tank
        /// kept at the door shuts nothing.
        ///
        /// **At the tour's end it owes the tour's hand-off** (`tourHandOff`): the tank
        /// of the companion the tour chose, to every reader who could start a tank -
        /// a paying one, and one with a free tank still due, which on a fresh
        /// install is everybody.
        public mutating func evaluateHardGate(_ reason: PaywallEntryPoint) {
            let entryPoint = pendingHardGate ?? tank.paywall?.entryPoint ?? reason
            var outcome = GateDecision.Outcome.allowed
            defer { recordGateDecision(outcome, entryPoint: entryPoint) }
            if reason == .onboardingCompleted, canStartNewTank {
                tourHandOff = PaywallFeature.tourHandOff(
                    from: tank.onboardingProfile,
                    entitlement: tank.entitlement
                )
            }
            // Premium is the end of it.
            guard !tank.entitlement.isPremium else {
                pendingHardGate = nil
                tank.paywall = nil
                return
            }

            // So is a free tank still to start: nobody with one owed meets the door, and
            // nothing waits on StoreKit for them. A paywall the Home Screen gift opened on
            // purpose stays in front.
            //
            // A launch that finds a tank kept at the door owes its start, through the tour's
            // hand-off: that reader named it before the tank became free, and would otherwise
            // open on their finished tank with nothing saying the creature waits.
            if isFreeTankDue {
                pendingHardGate = nil
                if tank.paywall?.entryPoint != .homeScreenGift { tank.paywall = nil }
                if reason == .launchGate, tourHandOff == nil, let draft = tank.newTankDraft {
                    tourHandOff = PaywallFeature.keptTankHandOff(from: draft, entitlement: tank.entitlement)
                }
                return
            }

            // **A launch shuts the door only on a tank kept at it**, so with none kept it
            // has nothing to wait on StoreKit for either (`asksOnlyForAKeptTank`). Read on
            // the reason the gate was first asked for, so a launch never lets a held naming
            // confirm go.
            if (pendingHardGate ?? reason) == .launchGate, tank.newTankDraft == nil {
                pendingHardGate = nil
                return
            }

            // Hold rather than decide. `.notSubscribed` is also what a reinstall
            // reads before StoreKit has synced the account's purchases, and a
            // hard paywall is a much worse thing to get wrong than the offer this
            // replaced.
            //
            // **The first reason to reach the gate is the one it keeps**, which
            // matters on exactly one sequence and would be silent if it did not:
            // a fresh install whose StoreKit answer is slow reaches the gate
            // twice, once as the tour hands over and once from the launch
            // cascade a moment later, and the second would otherwise relabel the
            // first. `onboarding_completed` is the series with real history, so
            // it is the one that must survive.
            guard entitlementResolved else {
                outcome = .waiting
                pendingHardGate = pendingHardGate ?? reason
                return
            }

            // **A launch, or the tour's end, shuts the door only on a tank kept at it.**
            // The hard paywall is for somebody who named a new tank in the new-tank flow
            // and asked for it to start (`gateNamedTank`), so these bring it back only
            // while that tank is kept (`newTankDraft`). Somebody who finished their tank
            // and closed the app without getting that far opens it as they left it, and a
            // reader who reinstalled with their free tank spent finishes the tour onto the
            // new-tank flow; both meet the door at the next naming confirm. The tour's end
            // still waits for StoreKit above, since a subscriber's answer owes them the
            // tour's hand-off. Read on the reason the gate was first asked for, so neither
            // lets a held naming confirm go.
            if Self.asksOnlyForAKeptTank(pendingHardGate ?? reason), tank.newTankDraft == nil {
                pendingHardGate = nil
                return
            }

            // An unfinished tank is the one thing that opens the door without
            // paying: the run you are on is the run you finish. It also clears
            // any paywall already up, which is what lets a CloudKit restore
            // landing a running tank take the gate back down.
            if PremiumGate.hasRunningTank(tank.currentTank) {
                pendingHardGate = nil
                // A restored running tank clears an automatic gate, while an offer
                // explicitly opened from the Home Screen stays in front.
                if tank.paywall?.entryPoint != .homeScreenGift { tank.paywall = nil }
                return
            }

            pendingHardGate = nil
            outcome = .paywallRequested
            guard tank.paywall == nil else { return }
            tank.presentPaywall(entryPoint: reason, presentation: .guided)
        }

        /// The moments that shut the gate only on a tank kept at the naming confirm: a launch,
        /// and the tour's end. Nobody asked for a tank at either.
        static func asksOnlyForAKeptTank(_ reason: PaywallEntryPoint) -> Bool {
            reason == .launchGate || reason == .onboardingCompleted
        }

        public mutating func presentHomeScreenGift() -> Bool {
            guard entitlementResolved, !tank.entitlement.isPremium else { return false }
            pendingHardGate = nil
            tank.presentPaywall(entryPoint: .homeScreenGift, presentation: .guided)
            return true
        }

        fileprivate mutating func recordGateDecision(_ outcome: GateDecision.Outcome, entryPoint: PaywallEntryPoint) {
            lastGateDecision = GateDecision(
                entryPoint: entryPoint,
                outcome: outcome,
                entitlementResolved: entitlementResolved,
                isPremium: tank.entitlement.isPremium,
                tankStatus: tank.currentTank.map { $0.isCompleted ? "completed" : "running" } ?? "none"
            )
        }

        /// Re-runs a held evaluation now that the launch reconcile has answered.
        /// A no-op when nothing is held, which is every launch but one that
        /// reached the gate before StoreKit did.
        public mutating func settleHardGate() {
            guard let reason = pendingHardGate else { return }
            pendingHardGate = nil
            evaluateHardGate(reason)
        }

        /// What the paywall that is up owes a reader StoreKit has just said already pays.
        ///
        /// The saved entitlement decides the gate at launch without waiting whenever an earlier
        /// launch has resolved, so a reader who subscribed since - in iOS Settings, on another
        /// device - is shown the paywall before StoreKit answers. `settleHardGate` has nothing
        /// held to settle then, so this is what takes it back down. It goes through the
        /// paywall's own `subscribed` delegate so the tour's creature, the widget how-to and the
        /// reveal's analytics all happen as they do for a restore.
        public var paywallOutcomeOwed: PaywallFeature.Outcome? {
            tank.paywall?.outcomeForExistingSubscriber(tank.entitlement)
        }

        /// Whether the hard gate stands between the reader and the app: held for StoreKit's
        /// answer, or its paywall up.
        ///
        /// `AppFeature` keeps the What's New sheet off the screen while this is true. The
        /// cover is presented from this stack and that sheet over the tabs, and nothing orders
        /// the two. With the sheet up first, the cover goes up and SwiftUI takes the sheet down
        /// under it, spending the update after a few seconds on screen (measured on the iOS
        /// 26.5 and 27.0 simulators); asked for together, which one shows was not measured.
        public var isHardGateHeldOrUp: Bool {
            pendingHardGate != nil || tank.paywall != nil
        }

        /// Opens - or restarts - the new-tank flow at its theme step.
        ///
        /// **With no `preferredSpecies` the theme step opens on nothing chosen.**
        /// It used to open on the first non-premium theme so Continue was
        /// reachable in one tap, which is a real cost to give up - but a seed is
        /// also an answer the app supplies on the user's behalf, and the one it
        /// supplied was Freshwater: the free biome, pre-picked on the screen
        /// selling four paid ones, with its water already painted behind the
        /// cards. A tap through without reading chose it. With one, the theme
        /// step opens on that species' theme and the species step will open with
        /// it already selected - that seed survives because the user really did
        /// choose it, on the Gallery screen they came from.
        ///
        /// **Where it opens depends on whether there is a tank.** With one - a
        /// completed tank, the only kind that admits a new flow - the step is
        /// pushed, so back returns to the creature they just finished. With none
        /// the tab's root already *is* the theme step, so there is nothing to
        /// push: it resets that root instead, and clearing the path is what
        /// brings it back into view if the flow was left part-way.
        ///
        /// Shared by the two remaining entries into the flow: the completed-scene
        /// "Start a new tank" CTA (arriving as
        /// `TankFeature.Action.startNewTankTapped`), and the cross-tab hop from a
        /// Gallery species detail's "Raise this one next". The empty-state CTA
        /// used to be a third and is gone with the empty state. A purchase made
        /// with a creature chosen before paying was a fourth; it skips the flow
        /// and starts that creature's tank (`startChosenTank`).
        public mutating func openNewTankFlow(preferredSpecies: Species? = nil) {
            // Pixfin forbids mid-tank abandonment. Guarded here rather than only
            // at the call sites because the naming step's confirm writes
            // `@Shared(.currentTank)` unconditionally - a flow opened over a
            // live tank would end by silently destroying it.
            guard Tank.allowsNewTank(currentTank: tank.currentTank) else { return }

            // **Open for everybody, paying or not.** Starting a tank is a premium
            // act (`PremiumGate.allowsNewTank`), but the door is the naming step's
            // confirm, not this tap: the reader chooses a biome, a scene and a
            // creature and names it, and the paywall then opens on a creature that
            // is already theirs (`gateNamedTank`).

            let preferred = preferredSpecies
            pendingPreferredSpecies = preferred

            // Restart rather than append: the flow may already be part-way open
            // (left mid-way, re-entered from the Gallery), and a second theme
            // step pushed onto a live flow would corrupt the stack. Clearing is
            // also what reveals the root picker again in the no-tank case below.
            path = StackState()

            guard tank.currentTank != nil else {
                // No tank, so the tab's root is the theme step already. Seating
                // a second one on the path would push the same screen over
                // itself, which is what the Gallery hop did the moment the empty
                // state stopped standing between the tab and the flow.
                newTankRoot = ThemePickerFeature.State(selectedTheme: preferred?.theme)
                return
            }

            // Every theme is open to everybody, so a preselection needs no
            // filtering of its own.
            path.append(.themePicker(ThemePickerFeature.State(
                selectedTheme: preferred?.theme
            )))
        }

        /// Stops a tank named in the new-tank flow at the door: keeps it
        /// (`TankFeature.State.newTankDraft`) and puts the paywall up over the naming
        /// step, which opens on it.
        ///
        /// **Kept, because declining must not throw away a creature the reader has
        /// just named.** The next launch's paywall opens on it too, and a purchase, a
        /// restore or a redeemed code starts it (`handOff`), so nobody is asked the
        /// four questions again.
        ///
        /// A gate held for StoreKit's first answer puts nothing up, and the step
        /// stays where it is: once StoreKit has answered, either the paywall is up or
        /// the reader pays and the next tap on the confirm starts the tank.
        mutating func gateNamedTank(_ draft: NewTankDraft) {
            guard Tank.allowsNewTank(currentTank: tank.currentTank) else { return }
            tank.reduce(newTankDraft: draft)
            evaluateHardGate(.newTankGate)
        }

        /// Whether the tab is showing the new-tank flow's theme step in place of
        /// a tank. The view's root switch, and the reason `newTankRoot` is held
        /// rather than seated on demand.
        var showsNewTankRoot: Bool { tank.currentTank == nil }

        /// What the tab announces when nothing is pushed - which is no longer a
        /// constant. It is the tank when there is one and the flow's theme step
        /// when there is not, so a reveal names the screen actually revealed and
        /// `tank_viewed` cannot fire for a tab showing a picker.
        var rootScreen: AnalyticsScreen { showsNewTankRoot ? .themePicker : .tank }

        /// Commits a theme and pushes the scene step.
        ///
        /// A helper rather than two copies because the theme step has two mounts
        /// - the tab's root with no tank, and a pushed element over a completed
        /// one - and everything that happens when a theme is committed is the
        /// same from either.
        ///
        /// **The scene step opens on nothing chosen.** It used to be seeded with
        /// the theme's canonical default so Continue was reachable in one tap,
        /// which is the same trade the theme step's own seed was: a scene the app
        /// picked, rendered as the step's backdrop, indistinguishable at a glance
        /// from one the user picked. The backdrop still shows that default, which
        /// is honest - a biome *has* been chosen - and the rows still preview
        /// each scene, so nothing about the step got quieter except the answer it
        /// was putting in the user's mouth.
        mutating func pushJourneyStep(theme: SpeciesTheme) {
            // A pre-seeded species survives only while the committed theme
            // still matches it: the species step lists `species(in: theme)`,
            // so a species from another theme could never be among the rows
            // it would preselect. This is the moment the theme choice is
            // *committed* - tapping a theme cell emits no delegate - so it
            // is the only place the mismatch can be detected.
            if pendingPreferredSpecies?.theme != theme {
                pendingPreferredSpecies = nil
            }
            path.append(.journeyPicker(JourneyPickerFeature.State(theme: theme)))
        }

        /// Whether a new tank may be started right now, rather than declined (a
        /// tank is still running) or gated (nobody is paying).
        ///
        /// The question the naming step's confirm answers before it starts a tank,
        /// asked on its own by the one caller that must never reach the gate branch:
        /// a purchase on the paywall, which starts the tank of the creature chosen
        /// before it. An entitlement slice that had not yet caught up with that
        /// purchase would otherwise put the paywall straight back up over somebody
        /// who has just paid; with this, they land on the tank and start from its
        /// own CTA. The analytics map reads it too, to know whether the purchase
        /// revealed the tank that was there or started a new one.
        var canStartNewTank: Bool {
            PremiumGate.allowsNewTank(
                currentTank: tank.currentTank,
                entitlement: tank.entitlement,
                tanksStarted: tank.lifetimeTanksStarted,
                firstTankStarted: tank.firstTankStarted,
                secondTankStarted: tank.secondTankStarted
            )
        }

        /// Whether the next tank started here is a free one (`PremiumGate.isFreeTankDue`).
        var isFreeTankDue: Bool {
            PremiumGate.isFreeTankDue(
                currentTank: tank.currentTank,
                tanksStarted: tank.lifetimeTanksStarted,
                firstTankStarted: tank.firstTankStarted,
                secondTankStarted: tank.secondTankStarted
            )
        }

        /// Starts the tank of the creature chosen before paying - on the tour's
        /// companion page, or in the new-tank flow stopped at the naming confirm
        /// (`NewTankDraft`) - in the water it was chosen in, so the cover comes down
        /// on it already swimming.
        ///
        /// **It skips the new-tank flow on purpose.** The person picked a tank
        /// before paying - a creature in a scene - so walking them back through
        /// theme, scene, creature and name would ask four questions they have
        /// already answered: they land on the creature they chose rather than on a
        /// picker offering it again. It carries the name given on the tour's or the
        /// flow's naming page, or the pet name its species suggests
        /// (`Species.defaultCompanionName`, the placeholder the naming step shows) when
        /// nobody named it, and the colouring picked there. Both stay open for the
        /// tank's whole life: the creature's detail sheet renames and recolours it.
        ///
        /// Committed through `confirmNewTank`, the path the naming step's confirm
        /// takes, so the tank is built, anchored, counted and reported exactly as
        /// one started from the flow is - `tank_created` and `tank_viewed` both
        /// come from Tank's `tankStarted` delegate once it exists.
        ///
        /// Guarded on the predicate the naming confirm gates on, because the
        /// commit writes `@Shared(.currentTank)` unconditionally: a running tank is
        /// never replaced and a free user is never handed one. Declining is silent,
        /// and the cover still comes down, on whatever the tank tab already shows.
        public mutating func startChosenTank(
            species: Species,
            journeyID: Journey.ID?,
            name: String? = nil,
            variantID: String? = nil,
            using repository: any JourneyRepository
        ) -> Effect<TankFeature.Action> {
            guard canStartNewTank else { return .none }
            let journey = TankNavigationStackFeature.journey(
                for: species,
                chosenJourneyID: journeyID,
                in: repository
            )
            // Nothing is pushed while the hard paywall is up - the flow needs premium
            // to open - so this is insurance rather than a pop anyone sees, and it
            // keeps the seed from outliving a flow that will never finish.
            path = StackState()
            pendingPreferredSpecies = nil
            return tank.confirmNewTank(
                theme: species.theme,
                journey: journey,
                species: species,
                name: name ?? species.defaultCompanionName,
                variantID: variantID
            )
        }

        /// What a reader is owed once they are premium: the widget how-to for the places the
        /// tour's placement page asked about, and the tank of the creature they chose, started
        /// outright (`startChosenTank`).
        ///
        /// One path for both ways it arrives. The paywall hands it back in `Outcome` on a
        /// purchase, a restore or a redeemed code; the tour's reader never meets the paywall and
        /// is owed the tour's `Outcome` instead
        /// (`tourHandOff`). So neither can start a tank, name it or promise a how-to the other
        /// would not.
        mutating func handOff(
            _ outcome: PaywallFeature.Outcome,
            using repository: any JourneyRepository
        ) -> Effect<TankFeature.Action> {
            oweWidgetGuide(for: outcome.placements)
            guard let species = outcome.chosenSpecies else { return .none }
            return startChosenTank(
                species: species,
                journeyID: outcome.chosenJourneyID,
                name: outcome.chosenName,
                variantID: outcome.chosenVariantID,
                using: repository
            )
        }

        /// Lets the tour's hand-off go without starting its tank, when the launch restore
        /// has taken too long to answer (`AppFeature`). Starting it anyway could put a new
        /// tank over a returning subscriber's own before that tank comes back; this way the
        /// reader chooses on the theme step, which is where they would be without a hand-off
        /// at all. The how-to the tour asked for is still owed, for the first tank they start
        /// - the rule a purchase that starts nothing keeps.
        public mutating func forgoTourHandOff() {
            guard let outcome = tourHandOff else { return }
            tourHandOff = nil
            oweWidgetGuide(for: outcome.placements)
        }

        /// The widget how-to the tour's placement page promised ("We'll show you how"), owed to
        /// the tank and shown once it is in front of the reader. Only a tour hands places back,
        /// and "Just in the app" asks for no how-to at all. Owed whether or not a tank starts
        /// with it: a reader left on the theme step meets it over the first tank they start.
        private mutating func oweWidgetGuide(for placements: Set<OnboardingProfile.Placement>?) {
            guard let placements, let guide = WidgetGuide(placements: placements) else { return }
            tank.reduce(widgetGuideOwed: guide)
        }

        /// Opens the colour-morph sheet on one particular variety, for the
        /// cross-tab hop out of that variety's encyclopedia entry. Returns
        /// whether the sheet actually opened, so the caller can tell a silent
        /// refusal from a presentation without reaching into Tank's own state
        /// to look.
        ///
        /// Lives here rather than on `TankFeature` for the reason
        /// `openNewTankFlow` does: `AppFeature` owns cross-tab routing and this
        /// state owns what the Tank tab looks like when it arrives, so the
        /// caller announces an intent and this decides what to open.
        ///
        /// **The sheet is built exactly as the creature detail sheet's colour row
        /// builds its own, and only then is the selection moved.** `selecting:` is not a
        /// "show me this one" argument - it means the morph the creature is
        /// *already wearing*, and passing the requested variety in there would
        /// tell the sheet the fish is wearing something it is not.
        ///
        /// It no longer decides whether the strip offers the way back to the
        /// species' own colouring, which it did while a morph cost money: that
        /// is derived from the entry point now, and it leads the strip over any
        /// running tank. So the two orderings build the same sheet today, and
        /// what this one keeps is an argument that tells the truth about the
        /// fish - the mix-up used to be visible, as a tank that had never owned
        /// a morph handed a revert entry with nothing to revert to.
        ///
        /// Every precondition is re-checked here rather than trusted from the
        /// other tab: the entry's CTA is drawn against a live read of the tank,
        /// but a wrist log or a background step delivery can complete that tank
        /// between the render and the tap, and the trip through two reducers is
        /// another window again. A refusal is silent - the user lands on the
        /// Tank tab, which is the honest answer to "put this on my creature"
        /// when the creature has just finished.
        @discardableResult
        public mutating func openMorph(
            species: Species,
            variantID: String,
            using repository: any VariantRepository
        ) -> Bool {
            guard
                let currentTank = tank.currentTank,
                !currentTank.isCompleted,
                currentTank.companionSpecies.id == species.id
            else { return false }

            // Re-derived rather than read: `availableMorphs` is resolved by the Tank
            // tab's own load, and a user who launched onto the Gallery tab and
            // browsed straight to a variety has never triggered it - so trusting
            // the stored array would drop the tap on exactly the path this
            // feature exists to serve.
            tank.resolveMorphs(using: repository)
            guard tank.availableMorphs.contains(where: { $0.id == variantID }) else { return false }

            tank.morphSheet = MorphFeature.State(
                species: currentTank.companionSpecies,
                variants: tank.availableMorphs,
                entryPoint: .encyclopedia,
                selecting: currentTank.variantID
            )
            tank.morphSheet?.selectedVariantID = variantID
            return tank.morphSheet != nil
        }

        /// The Gallery's empty Memories button: starts a memory on the running tank, as its
        /// camera button does, and says whether it did. Only from the tank itself, never over a
        /// pushed flow; a refusal is silent, and the reader lands on the Tank tab, where the
        /// camera button is.
        @discardableResult
        public mutating func openMemory() -> Bool {
            guard path.isEmpty else { return false }
            return tank.startMemory()
        }

        #if DEBUG
        /// Development builds only: puts the tank back to its first day
        /// (`TankFeature.Action.debugResetTank`), for the DEBUG section at the foot of Settings.
        ///
        /// Closes a new-tank flow left open over the tank first. "Start a new tank" pushes that
        /// flow over a finished tank, and with the tank running again under it the flow's
        /// confirm would replace a running tank - the abandonment `openNewTankFlow` refuses to
        /// open a flow for.
        public mutating func debugResetTank() -> Effect<TankFeature.Action> {
            guard tank.currentTank != nil else { return .none }
            path = StackState()
            pendingPreferredSpecies = nil
            return .send(.debugResetTank)
        }

        /// Replacing a creature also dismisses any new-tank flow left over a completed tank.
        public mutating func debugSelectCreature(id: String, journeyID: String? = nil) -> Effect<TankFeature.Action> {
            guard let current = tank.currentTank,
                  current.companionSpecies.id != id else { return .none }
            path = StackState()
            pendingPreferredSpecies = nil
            return .send(.debugCreatureSelected(id, journeyID: journeyID))
        }
        #endif
    }

    public struct GateDecision: Equatable, Sendable {
        public enum Outcome: String, Sendable {
            case waiting
            case allowed
            /// Matched by string in `AnalyticsEvent.isDeliverableInBackground`, the only
            /// outcome sent from a backgrounded app; renaming it silently gates it too.
            case paywallRequested = "paywall_requested"
        }

        public let entryPoint: PaywallEntryPoint
        public let outcome: Outcome
        public let entitlementResolved: Bool
        public let isPremium: Bool
        public let tankStatus: String

        public var analyticsProperties: [AnalyticsParameterId: AnalyticsValue] {
            [
                .entryPoint: .string(entryPoint.rawValue),
                .gateDecision: .string(outcome.rawValue),
                .entitlementResolved: .bool(entitlementResolved),
                .isPremium: .bool(isPremium),
                .tankStatus: .string(tankStatus),
            ]
        }
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case tank(TankFeature.Action)
        /// The theme step mounted as the tab's root, for a user with no tank.
        /// Its delegates are handled exactly as the pushed step's are - see
        /// `pushJourneyStep`.
        case newTankRoot(ThemePickerFeature.Action)
        /// This tab came back on screen, so whatever it is showing re-reports itself.
        ///
        /// Routed here rather than decided in `AppFeature`, because a tab keeps its
        /// navigation stack while it is away: returning to one mid-flow reveals a pushed
        /// picker, not the root, and only this feature can see which. `AppFeature` announces
        /// the `$screen` for both cases already, so this adds the view event and nothing
        /// else.
        ///
        /// On this stack a pushed picker gets the screen and nothing else. Its four
        /// destinations are the steps of a linear funnel, so re-reporting one the user never
        /// left would count it as another entry and inflate every rate measured against it -
        /// the same rule the pop case in the analytics map below states. The Gallery stack's
        /// twin answers the opposite way, because its destinations are browse surfaces.
        case tabReappeared
        /// The launch restore has answered, so the tour's hand-off can be paid (`tourHandOff`).
        /// Sent by `AppFeature`, which sees both halves: the hand-off owed at the tour's end,
        /// and CloudSync reporting the restore.
        case tourHandOffDue
    }

    @Dependency(\.journeyRepository) var journeyRepository

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(\.tank, action: \.tank, TankFeature.init)
        Scope(\.newTankRoot, action: \.newTankRoot, ThemePickerFeature.init)
        Reduce { state, action in
            switch action {

            case .tank(.startNewTankTapped):
                guard state.path.isEmpty, state.rootScreen == .tank,
                      state.tank.paywall == nil, state.pendingHardGate == nil,
                      Tank.allowsNewTank(currentTank: state.tank.currentTank) else { return .none }
                state.openNewTankFlow()
                return .none

            // Explicit requests still use the same helper and premium gate. The
            // celebration's button is handled above without an intermediate delegate.
            case .tank(.delegate(.openNewTankFlow)):
                state.openNewTankFlow()
                return .none

            // A purchase made with a creature chosen before paying - on the tour, or
            // named in the new-tank flow and stopped at the door - starts that
            // creature's tank, in the water it was chosen in. The person picked someone before paying,
            // so the cover comes down on that creature already swimming - not on an
            // empty tank and a second CTA, and not on a picker asking the question
            // again. `startChosenTank` has the reasons.
            //
            // Tank sees the action first and has already taken the sheet down; the
            // tank is committed by the `.send` this returns, which the store
            // delivers synchronously inside the same send, so the cover slides away
            // onto the creature rather than a frame of the empty state. Guarded on
            // `canStartNewTank` inside the helper, so a slice that lags the purchase
            // leaves them on the tank tab rather than putting the gate back up.
            //
            // The widget how-to for the places the tour asked about is owed here too,
            // and shown once the tank is in front of the reader - after the cover has
            // come down on the companion swimming. `handOff` has both halves, because the
            // tour's reader is owed the same two.
            case let .tank(.paywall(.presented(.delegate(.subscribed(outcome))))):
                return state.handOff(outcome, using: journeyRepository).map(Action.tank)

            case .tank(.paywall(.presented(.delegate(.dismissed)))):
                // Closing the optional gift still respects the app's normal hard gate.
                guard state.tank.paywall == nil else { return .none }
                state.evaluateHardGate(.launchGate)
                return state.tank.paywall == nil
                    ? .none
                    : .send(.tank(.paywall(.presented(.onLoad))))

            // The tour's hand-off, now that the launch restore has answered. Taken off the state before it is paid, so it is paid
            // once; `handOff` declines to start anything over a tank the restore brought
            // back that is still running, exactly as it does for a purchase.
            case .tourHandOffDue:
                guard let outcome = state.tourHandOff else { return .none }
                state.tourHandOff = nil
                return state.handOff(outcome, using: journeyRepository).map(Action.tank)

            // Theme step Continue → push the journey step, from whichever mount
            // the step was on. Both cases do the same thing and say so by
            // calling the same helper: the pushed step and the root step are one
            // screen, and a rule that held for one of them only would be a bug
            // waiting on whichever mount somebody forgot.
            case let .path(.element(_, action: .themePicker(.delegate(.themeSelected(theme))))):
                state.pushJourneyStep(theme: theme)
                return .none

            // The root mount - the tab with no tank. No gate here: the door is the
            // naming step's confirm, for this mount as for the pushed one. Anybody
            // without a subscription and with no tank is stopped at launch, unless
            // a free tank is still due, so the readers who reach this are the free
            // tanks' and the seconds before StoreKit has answered.
            case let .newTankRoot(.delegate(.themeSelected(theme))):
                state.pushJourneyStep(theme: theme)
                return .none

            case .newTankRoot:
                return .none

            // Journey step Continue → push the species step. Theme and
            // journey are threaded through so the species step can pass them
            // forward to naming without walking the path back.
            case let .path(.element(_, action: .journeyPicker(.delegate(.journeySelected(theme, journey))))):
                state.path.append(.speciesPicker(SpeciesPickerFeature.State(
                    theme: theme,
                    journey: journey,
                    // Deliberately not cleared on consumption: the species list
                    // depends on the theme alone, so backing out to change the
                    // journey and coming forward again should land on the same
                    // preselection.
                    preselectedSpecies: state.pendingPreferredSpecies
                )))
                return .none

            // Species step Continue → push the naming step.
            case let .path(.element(_, action: .speciesPicker(.delegate(.speciesSelected(theme, journey, species))))):
                state.path.append(.creatureNaming(CreatureNamingFeature.State(
                    theme: theme,
                    journey: journey,
                    species: species
                )))
                return .none

            // Naming step Confirm → collapse the entire flow off the path and
            // hand the values to Tank for commit.
            // Morph sheet tap → seat the sheet in Tank's slot, without popping
            // the naming step (this stack's view presents it). Seated there
            // rather than on the step because
            // confirming a tank collapses this whole path, which cancels the
            // in-flight effects of every element removed - and choosing a morph
            // at this step is itself what confirms the tank.
            case let .path(.element(_, action: .creatureNaming(.delegate(.morphSheetRequested(species, variants))))):
                state.tank.presentMorph(species: species, variants: variants)
                return .none

            // The sheet reports which morph was confirmed, and during the
            // CREATION flow that ENDS the flow: the pick is pushed into the
            // naming step and the step is confirmed for the user, so the tank
            // starts on the same tap that chose the creature.
            //
            // Returning them to the naming screen was the first cut and it read
            // as a receipt - a row saying "Included" above a Start tank button,
            // asking someone who had just paid to confirm a second time. The
            // sheet's CTA there says "Raise this one", which is a start action
            // rather than a selection, so finishing the flow is what makes that
            // copy true. It applies to a subscriber's free apply as well, since
            // one button landing on two different outcomes is the thing that
            // stops a control being predictable.
            //
            // It goes through the child's `confirmTapped` rather than calling
            // `confirmNewTank` from here, which buys three things: the name is
            // trimmed and clamped by the very code path a tapped Start tank
            // uses, `theme_picker_confirmed` still fires so the funnel keeps its
            // terminal step, and the empty-name case needs no handling - that
            // guard already exists, so someone who cleared the field stays on
            // the screen with their morph recorded rather than starting a tank
            // with no name.
            //
            // The pick is pushed in through the child's own `reduce(...)` rather
            // than written directly, per the parent-to-child rule. Seen here
            // rather than delegated onward by Tank because this feature scopes
            // Tank, so the sheet's action passes through it.
            //
            // Tank sees the same action first and handles the OTHER surface -
            // a variety's encyclopedia entry over a running tank, where the morph is written
            // straight onto `currentTank`. The two never both fire: mid-tank
            // this path is empty, because a tank cannot be started while one is
            // running, and mid-creation there is no active tank to write to.
            case let .tank(.morphSheet(.presented(.delegate(.applied(variantID))))):
                guard
                    let namingID = state.path.ids.last,
                    state.path[id: namingID, case: \.creatureNaming] != nil
                else { return .none }
                state.path[id: namingID, case: \.creatureNaming]?
                    .reduce(chosenVariantID: variantID)
                return .send(.path(.element(
                    id: namingID,
                    action: .creatureNaming(.confirmTapped)
                )))

            case let .path(.element(_, action: .creatureNaming(.delegate(.confirmed(theme, journey, species, name, variantID))))):
                // **The door.** Past the free tanks a new tank is a premium act, so
                // for anybody not paying the paywall goes up over the step instead, on the
                // tank just named, and the tank is kept until a purchase starts it.
                guard state.canStartNewTank else {
                    state.gateNamedTank(NewTankDraft(
                        species: species,
                        journeyID: journey.id,
                        name: name,
                        variantID: variantID
                    ))
                    return .none
                }
                state.recordGateDecision(.allowed, entryPoint: .newTankGate)
                state.path = StackState()
                // The seed dies with the flow it seeded - otherwise a later
                // "Start a new tank" from the completed scene would silently
                // re-seed a stale species.
                state.pendingPreferredSpecies = nil
                return state.tank
                    .confirmNewTank(
                        theme: theme,
                        journey: journey,
                        species: species,
                        name: name,
                        variantID: variantID
                    )
                    .map(Action.tank)

            // Only when the tank itself is what came back. A tab returned to mid-flow
            // reveals a pushed picker, which `AppFeature` announces the screen for and which
            // deliberately does NOT re-report its view event - see the pop case in the
            // analytics map below for why those four are different from a browse surface.
            case .tabReappeared:
                guard Self.revealedScreen(surviving: state.path.ids, in: state.path, root: state.rootScreen) == .tank else {
                    return .none
                }
                return .send(.tank(.tabReappeared))

            // Abandoning the flow drops the pre-seed with it. The theme step is
            // always the flow's root (every other Tank surface is a sheet), so
            // popping it collapses everything. `forEach` pops *after* the base
            // reducer runs, so the element is still in the stack to identify
            // here - checking `path.isEmpty` afterwards would never be true.
            case let .path(.popFrom(id)):
                if state.path[id: id, case: \.themePicker] != nil {
                    state.pendingPreferredSpecies = nil
                }
                return .none

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .analytics { state, action in
            switch action {

            case .tank(.startNewTankTapped):
                // Read before opening the flow: a second tap finds a picker,
                // paywall, or gate waiting for StoreKit. A held gate has no
                // visible cover yet, but is already an accepted entry.
                guard state.path.isEmpty, state.rootScreen == .tank,
                      state.tank.paywall == nil, state.pendingHardGate == nil,
                      Tank.allowsNewTank(currentTank: state.tank.currentTank) else { return [] }
                return [.track(.init(
                    id: .tankStartNewTapped,
                    properties: [.isPremium: .bool(state.tank.entitlement.isPremium)]
                ))]

            // Tapping back reveals whatever is under the popped screen. Pushes need no
            // equivalent: a freshly pushed destination announces itself on its own load.
            //
            // The revealed picker is NOT told to re-report its view event, which the
            // Gallery stack does do for the two browse destinations it can reveal. The
            // difference is what the events mean. `theme_picker_viewed` and its three
            // siblings are the steps of a linear funnel, so re-reporting on a
            // back-navigation would count a step the user is retreating through as another
            // entry into it and inflate every conversion rate measured against it. A
            // browse surface has no such reading - the catalog appearing again really is
            // the catalog appearing again. Revisit only alongside a decision about what
            // those four funnel steps should count.
            case let .path(.popFrom(id)):
                // Announce only when the pop actually changes the screen. Popping a
                // destination that never announced one displaces nothing, so re-announcing
                // the screen already showing just double counts it - which is what browsing
                // the encyclopedia did, once per species opened.
                let surviving = Self.idsSurviving(popFrom: id, in: state.path)
                let before = Self.revealedScreen(surviving: state.path.ids, in: state.path, root: state.rootScreen)
                let after = Self.revealedScreen(surviving: surviving, in: state.path, root: state.rootScreen)
                return before == after ? [] : Self.revealCommands(after, tank: state.tank)

            // Confirming a name collapses the whole flow and reveals the tank underneath.
            //
            // The screen only, and deliberately not `revealCommands`: this closure runs
            // before the base reducer, so the tank being revealed has not been created
            // yet and a `tank_viewed` built here would describe the previous creature or
            // none at all. A screen event carries no payload, so it is safe this early.
            // `TankFeature` emits the matching view event from its `tankStarted` delegate,
            // which re-enters the chain once the tank is real.
            // Unless the gate stops it: the step stays and the paywall covers it, and the
            // paywall announces itself. Same predicate as the reducer's, read pre-base,
            // since nothing it reads moves on this action.
            case .path(.element(_, action: .creatureNaming(.delegate(.confirmed)))):
                guard state.canStartNewTank else { return [] }
                return [.screen(.tank)]

            // The morph sheet is seated on Tank while the naming step is pushed
            // above, so closing it reveals the picker on one of its two routes
            // and the tank on the other, and only this feature can see which.
            //
            // It was the one sheet on Tank that announced NOTHING on close - not even a
            // screen, which every other reveal in the app does - so `$screen_name` kept
            // reading `morph` for everything that followed. A device log recorded
            // eight events that way in one session.
            case .tank(.morphSheet(.presented(.delegate(.dismissed)))),
                 .tank(.morphSheet(.dismiss)):
                return Self.revealCommands(
                    Self.revealedScreen(surviving: state.path.ids, in: state.path, root: state.rootScreen),
                    tank: state.tank
                )

            // Closing the creature detail sheet reveals the tank. The sheet reports no screen
            // of its own, but the colour-morph sheet it opens over itself does (`morph`), and
            // nothing else re-reports on the way back - so without this every event after a
            // look at the colours kept reading `morph` until the next tab switch or return
            // from the background. The SCREEN only: `tank_viewed` on every close of a sheet
            // most people open just to look at their creature would inflate the tank's view
            // count against every earlier build. Only ever over the tank itself: the
            // creature is drawn only when nothing is pushed.
            case .tank(.simulation(.creatureDetail(.presented(.delegate(.dismissed))))),
                 .tank(.simulation(.creatureDetail(.dismiss))):
                guard state.path.isEmpty else { return [] }
                return [.screen(.tank)]

            // The hard paywall closes only on a purchase, and a purchase reveals the
            // tank underneath - the tab loaded under the sheet and reported nothing,
            // so this carries its whole report.
            //
            // **Unless a creature was chosen on the paywall**, in which case the same
            // action starts that creature's tank, and the tank revealed is the new
            // one - which does not exist yet while this closure runs, since it runs
            // before the base reducer. So the screen only, exactly as the naming
            // step's confirm announces it: a `tank_viewed` built here would describe
            // the empty state nobody saw, and Tank emits the real one, beside
            // `tank_created`, from its `tankStarted` delegate once the tank is real.
            // Read off the same predicate the reducer starts the tank on, so the two
            // cannot disagree; pre-base is fine, because nothing the predicate reads
            // moves on this action.
            case let .tank(.paywall(.presented(.delegate(.subscribed(outcome))))):
                if outcome.chosenSpecies != nil, state.canStartNewTank { return [.screen(.tank)] }
                // **With no tank the cover comes off the theme step, and that
                // step announces itself.** It is withheld from the hierarchy
                // while the paywall is up (see `TankNavigationStack`), so it
                // mounts on the way out and its own `.onLoad` carries both the
                // screen and `theme_picker_viewed`. Announcing here as well
                // would put the screen on record twice for one reveal. This is
                // the one revealed screen that reports itself - a *pushed*
                // picker is already on screen and deliberately silent, which is
                // exactly why the reveal has to speak for that one.
                if state.showsNewTankRoot, state.path.isEmpty { return [] }
                return Self.revealCommands(
                    Self.revealedScreen(surviving: state.path.ids, in: state.path, root: state.rootScreen),
                    tank: state.tank
                )

            // The tour's hand-off reports the tank it starts the way a purchase's does: the
            // screen from here, then `tank_created` and `tank_viewed` from Tank's `tankStarted`
            // delegate once the tank exists. The screen is owed whatever the tab's root was,
            // because while the hand-off waited the tab drew only water, and that announces
            // nothing. Same predicate as the reducer's, read pre-base for the same reason the
            // purchase case gives: nothing it reads moves on this action.
            //
            // One reader it would misattribute: somebody who switched tabs in the moment the
            // restore took, whose next events would read `tank` until they moved. Their return
            // to the tab re-reports it, so the cost is a stamp on a few events, in a window of
            // about a second.
            case .tourHandOffDue:
                guard state.tourHandOff?.chosenSpecies != nil, state.canStartNewTank else { return [] }
                return [.screen(.tank)]

            // Applying is the third way the morph sheet closes, and the only one that needs
            // a condition. On a running tank it reveals the tank, exactly as a dismissal
            // does. At the naming step it does NOT reveal the picker: the apply confirms the
            // step, which collapses the whole flow and is already announced by the
            // `creatureNaming(.delegate(.confirmed))` case above. Announcing here too would
            // put a `theme_picker_naming` screen on record for the microseconds between.
            //
            // An empty path IS the running-tank case: the flow is the only thing this stack
            // ever pushes, so nothing is pushed unless a tank is being created.
            case .tank(.morphSheet(.presented(.delegate(.applied)))):
                guard state.path.isEmpty else { return [] }
                return Self.revealCommands(.tank, tank: state.tank)

            default:
                return []
            }
        }
    }
}

extension TankNavigationStackFeature {

    /// The journey a tank started from a choice made before paying swims in: the
    /// one it was chosen in, when that resolves to a scene of the creature's own
    /// biome, and the theme's default otherwise.
    ///
    /// The biome check is the product rule every tank keeps - a poison frog in
    /// deep-sea water is not a tank anyone could raise - applied here because the
    /// id arrives from another module, and a presenter that could not name a
    /// journey at all hands back `nil`. Falling back to the default mirrors what
    /// every render path does with an id it cannot resolve.
    static func journey(
        for species: Species,
        chosenJourneyID: Journey.ID?,
        in repository: any JourneyRepository
    ) -> Journey {
        if let chosenJourneyID,
           let chosen = repository.journey(id: chosenJourneyID),
           chosen.theme == species.theme {
            return chosen
        }
        return repository.defaultJourney(for: species.theme)
    }

    /// The screen a user is looking at once the stack settles to `ids`.
    ///
    /// Walks *down* from the top rather than reading it, because not every destination
    /// announces a screen. One that does not never displaced `$screen_name`, so the screen
    /// on show is the nearest one below it that did - and the root if none did.
    ///
    /// The walk is what makes `nil` unnecessary: the root always has a screen, so there is
    /// always an answer. An earlier cut returned the top's own screen and `nil` when it had
    /// none, which was wrong in both directions - it announced nothing when a paywall
    /// dismissed over a screenless destination (leaving `$screen_name` reading `paywall`),
    /// and it made every caller handle an optional that could not usefully be handled.
    /// `root` is what the tab shows under the stack, which is no longer always
    /// the tank: with none, the root is the flow's theme step. Passed rather
    /// than assumed, because the walk bottoms out on it and an assumed `.tank`
    /// would announce a tank screen for a screen showing a picker - and, worse,
    /// would hand `revealCommands` a `tank_viewed` for a tank that is not there.
    static func revealedScreen(surviving ids: some Sequence<StackElementID>,
                               in path: StackState<Path.State>,
                               root: AnalyticsScreen) -> AnalyticsScreen {
        for id in Array(ids).reversed() {
            if let screen = path[id: id]?.analyticsScreen { return screen }
        }
        return root
    }

    /// The commands for revealing `screen`: the screen always, plus the tab root's own
    /// view event when the screen revealed IS the root.
    ///
    /// `tank_viewed` has to mean the same thing however the tank came back - a tab switch,
    /// a sheet closing, a pop - or its count can't be read against `$screen`, which fires
    /// on every one of them. A pushed picker is left to announce itself; re-reporting one
    /// from here would mean rebuilding its payload in a feature that doesn't own it.
    static func revealCommands(_ screen: AnalyticsScreen,
                               tank: TankFeature.State) -> [AnalyticsCommand] {
        guard screen == .tank else { return [.screen(screen)] }
        // Through the tank's own builder, so a reveal carries the connect prompt's impression
        // exactly when every other report of the tank does.
        return [.screen(screen)] + TankFeature.tankViewedCommands(state: tank)
    }

    /// The ids left after `id` and everything pushed on top of it are popped.
    ///
    /// Reads the *pre-base* path on purpose: `forEach` pops after the base reducer runs,
    /// so at the moment this is computed the element being popped is still in the stack.
    /// That is the only reason the surviving prefix is knowable at all.
    static func idsSurviving(popFrom id: StackElementID,
                             in path: StackState<Path.State>) -> [StackElementID] {
        let ids = Array(path.ids)
        guard let index = ids.firstIndex(of: id) else { return ids }
        return Array(ids[..<index])
    }
}

extension TankNavigationStackFeature.State {

    /// The screen this tab is currently showing: the top of its navigation stack, or the
    /// root when nothing is pushed.
    ///
    /// Exposed for the tab bar. Switching tabs reveals a screen exactly as a pop does, and
    /// a tab keeps its stack while it is away - so coming back to a tab mid-flow reveals
    /// the pushed screen, not the root. `AppFeature` cannot work that out for itself, and
    /// guessing the root is wrong in precisely the case the user was in the middle of
    /// something.
    public var currentScreen: AnalyticsScreen {
        TankNavigationStackFeature.revealedScreen(surviving: path.ids, in: path, root: rootScreen)
    }
}

extension TankNavigationStackFeature.Path.State {

    /// The screen this destination announces for itself when pushed, so a pop back to it
    /// can announce the same one. `nil` for a destination that announces none.
    var analyticsScreen: AnalyticsScreen? {
        switch self {
        case .themePicker:    return .themePicker
        case .journeyPicker:  return .themePickerJourney
        case .speciesPicker:  return .themePickerSpecies
        case .creatureNaming: return .themePickerNaming
        }
    }
}


extension TankNavigationStackFeature.Path.State: Hashable {}

public struct TankNavigationStack: View {

    @Bindable var store: StoreOf<TankNavigationStackFeature>

    public init(store: StoreOf<TankNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(\.path, action: \.path)) {
            // The tab's root is the tank when there is one and the new-tank
            // flow's theme step when there is not. It used to be `TankView`
            // unconditionally, with a `.empty` phase drawing a hero glyph and a
            // CTA whose only job was to push that same theme step.
            //
            // The branch flips in the same frame the tank is committed: the
            // naming step's confirm clears the path and returns a `.send`, which
            // the store delivers inside the same send, so the stack pops and
            // reveals a tank rather than a flash of the picker it left.
            if store.showsTourHandOffBackdrop,
               let outcome = store.tourHandOff,
               let species = outcome.chosenSpecies {
                // The tour's reader, between the tour and their companion's tank: the water the tour ended in, and nothing on it, until the
                // launch restore answers (`tourHandOff`). In place of the theme step or
                // a finished tank, never of a running one - `showsTourHandOffBackdrop`.
                TourHandOffBackdrop(species: species, journeyID: outcome.chosenJourneyID)
            } else if store.showsNewTankRoot {
                // **It does not mount while the hard paywall covers the tab**,
                // which is this stack's version of a rule Tank applies inside
                // its own analytics: a screen that arrives covered reports
                // nothing until it is revealed. `ThemePickerView` announces
                // itself from `.onLoad`, and a parent cannot suppress that -
                // `Scope` runs the child, analytics and all, before this
                // feature's own `Reduce` ever sees the action. Withholding the
                // *mount* is the only lever left, and it puts the step's
                // `theme_picker_viewed` on the moment the cover comes off
                // rather than on every fresh install that reaches the gate and
                // never buys.
                if store.tank.paywall == nil {
                    ThemePickerView(store: store.scope(\.newTankRoot, action: \.newTankRoot))
                } else {
                    Color.clear
                }
            } else {
                TankView(store: store.scope(\.tank, action: \.tank))
            }
        } destination: { childStore in
            switch childStore.case {
            case let .themePicker(themePickerStore):
                ThemePickerView(store: themePickerStore)
            case let .journeyPicker(journeyPickerStore):
                JourneyPickerView(store: journeyPickerStore)
            case let .speciesPicker(speciesPickerStore):
                SpeciesPickerView(store: speciesPickerStore)
            case let .creatureNaming(creatureNamingStore):
                CreatureNamingView(store: creatureNamingStore)
            }
        }
        // **The hard paywall is presented here, not on `TankView`, and that is
        // load-bearing rather than tidy.** The state slot is still Tank's
        // (`TankFeature.State.paywall`, seated by `evaluateHardGate`) - only the
        // presentation lives up here, because `TankView` is not mounted at all
        // when there is no tank, and the gate's single most important moment is a
        // fresh install straight out of onboarding, which has none. Left on
        // `TankView` the cover would simply never appear for exactly the users it
        // exists to stop.
        //
        // A full-screen cover, not a sheet, and that is the "hard" in hard
        // paywall: a sheet can be swiped away, and a cover has no dismissal
        // gesture at all. The only thing that takes it down is a purchase.
        .fullScreenCover(item: $store.scope(\.tank.paywall, action: \.tank.paywall)) { childStore in
            PaywallView(store: childStore)
        }
        // **The colour-morph sheet is presented here too, for the cover's reason.** Its slot
        // is Tank's (`TankFeature.State.morphSheet`), seated by a variety's encyclopedia entry
        // over a running tank and by the naming step's morph row - and with no tank that step is pushed over
        // the theme-step root, with `TankView` not mounted. Left on `TankView`, the row seated
        // a sheet nothing presented, so it did nothing for anybody starting a tank with none
        // running.
        .sheet(item: $store.scope(\.tank.morphSheet, action: \.tank.morphSheet)) { childStore in
            MorphView(store: childStore)
        }
    }
}

/// The water the tour's reader waits in between the tour and their companion's tank
/// (`TankNavigationStackFeature.State.tourHandOff`), usually for about a second.
///
/// Drawn exactly as the tour's own backdrop draws the companion's journey - at the start of it,
/// with the depth layer - so the tour's last page, this and the tank that follows read as one
/// scene rather than three. The journey is the one the tank will start in, resolved by the rule
/// that starts it, and read straight from the bundled catalog for the reason the tour's backdrop
/// gives: it is pure bundled data.
private struct TourHandOffBackdrop: View {

    let species: Species
    let journeyID: Journey.ID?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TankBackgroundView(
            journey: TankNavigationStackFeature.journey(
                for: species,
                chosenJourneyID: journeyID,
                in: BundledJourneyRepository()
            ),
            progress: 0,
            reduceMotion: reduceMotion,
            showsDepthLayer: true
        )
        .ignoresSafeArea()
    }
}
