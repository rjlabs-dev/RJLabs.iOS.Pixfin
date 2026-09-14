import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import MorphOffer
// For `PaywallEntryPoint` — this feature never builds a paywall itself, but it
// is the one that knows WHICH locked card the user tapped, so it names the
// entry point when asking Tank to present.
import Paywall
import SwiftUI
import ThemePicker

/// Owns the Home tab's navigation stack. The path hosts the new-tank flow as
/// four separate pushed destinations — `ThemePickerFeature`,
/// `JourneyPickerFeature`, `SpeciesPickerFeature`, `CreatureNamingFeature` —
/// so the system back chevron handles step-to-step navigation between them
/// naturally. Other Tank surfaces (water log management, creature detail,
/// paywall) stay as sheet presentations on the root `TankFeature`.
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

        /// A species the user asked to raise from outside this tab (the
        /// "raise this one next" CTA on a Gallery species detail).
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
        /// The onboarding offer needs it because `tank.entitlement` alone cannot tell
        /// a free user from a subscriber StoreKit has not answered for yet: deleting
        /// the app takes the App Group container with it, so a reinstall starts with
        /// the slice back at its `.notSubscribed` default either way.
        @Shared(.entitlementResolved) var entitlementResolved: Bool

        /// The onboarding offer was asked for before the launch reconcile had
        /// answered, and is held until it does. See `offerOnboardingPaywall()`.
        var onboardingPaywallPending = false

        public init() {}

        /// Offers the guided paywall that follows the onboarding tour, on the Home
        /// tab before a tank exists.
        ///
        /// Made at once only when the answer is already in. A premium entitlement
        /// skips it outright. A `.notSubscribed` one is only trusted once the launch
        /// reconcile has confirmed it, because until then it is just the default a
        /// reinstall starts from: a subscriber who deleted the app and installed it
        /// again was shown this offer straight after the tour, decided on a slice
        /// nothing had filled yet. So an unconfirmed answer holds the offer instead,
        /// and `settleOnboardingPaywall(tankTabIsVisible:)` makes or drops it once
        /// StoreKit has answered.
        ///
        /// The reconcile starts at process launch, so the answer is usually in by
        /// the time the tour ends and the offer appears exactly as it always did.
        public mutating func offerOnboardingPaywall() {
            guard !tank.entitlement.isPremium else { return }
            guard entitlementResolved else {
                onboardingPaywallPending = true
                return
            }
            tank.presentPaywall(entryPoint: .onboardingCompleted, presentation: .guided)
        }

        /// Makes or drops a held onboarding offer, now that the launch reconcile has
        /// answered. A no-op when nothing is held, which is every launch but the one
        /// that ended a tour before StoreKit had answered.
        ///
        /// Dropped rather than kept for later when the answer is premium, and also
        /// when the user has already moved on from the screen the offer was meant
        /// for: the Tank tab's empty state, as the tour left it. Another tab, the
        /// new-tank flow, a tank already started, or a paywall they opened
        /// themselves from the crown would each put the offer on top of something
        /// they chose to do, and it is meant to come before the first tank rather
        /// than interrupt it. A free user who is dropped here meets the same guided
        /// flow again when their first tank completes.
        ///
        /// The empty state carries no other sheet - water, reminders, stats and the
        /// morph offer all need a tank or the flow - so the paywall slot is the only
        /// presentation left to check.
        public mutating func settleOnboardingPaywall(tankTabIsVisible: Bool) {
            guard onboardingPaywallPending else { return }
            onboardingPaywallPending = false
            guard
                !tank.entitlement.isPremium,
                tankTabIsVisible,
                path.isEmpty,
                tank.phase == .empty,
                tank.paywall == nil
            else { return }
            tank.presentPaywall(entryPoint: .onboardingCompleted, presentation: .guided)
        }

        /// Opens - or restarts - the new-tank flow at its theme step.
        ///
        /// With no `preferredSpecies` the theme step opens on the first
        /// non-premium theme so Continue is reachable in one tap; free themes
        /// are usable on every entitlement, so that is always a valid default.
        /// With one, the theme step opens on that species' theme and the
        /// species step will open with it already selected.
        ///
        /// Shared by all three entries into the flow: the empty-state CTA, the
        /// completed-scene "Start a new tank" CTA (both arriving as
        /// `TankFeature.Delegate.openNewTankFlow`), and the cross-tab hop.
        public mutating func openNewTankFlow(preferredSpecies: Species? = nil) {
            // Pixfin forbids mid-tank abandonment. Guarded here rather than only
            // at the call sites because the naming step's confirm writes
            // `@Shared(.currentTank)` unconditionally - a flow opened over a
            // live tank would end by silently destroying it.
            guard Tank.allowsNewTank(currentTank: tank.currentTank) else { return }

            // A premium species can only be preselected for an entitled user;
            // otherwise the seed would hand a free user a lit Continue button
            // into a theme the picker itself would have refused. Defensive in
            // v1 - the Gallery's locked cells open the paywall and the
            // Encyclopedia hides premium sections, so a free user cannot reach
            // a premium species' detail at all - but the guard is one line and
            // the failure it prevents is a dead end mid-flow.
            let preferred = preferredSpecies.flatMap {
                ($0.theme.isPremium && !tank.entitlement.isPremium) ? nil : $0
            }
            let defaultTheme = SpeciesTheme.allCases.first { !$0.isPremium } ?? .freshwater

            pendingPreferredSpecies = preferred
            // Restart rather than append: the flow may already be part-way open
            // (left mid-way, re-entered from the Gallery), and a second theme
            // step pushed onto a live flow would corrupt the stack. A no-op for
            // the two Tank CTAs, which can only fire from the root screen.
            path = StackState()
            path.append(.themePicker(ThemePickerFeature.State(
                selectedTheme: preferred?.theme ?? defaultTheme
            )))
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
        /// **The sheet is built exactly as the tank's own morph button builds
        /// it, and only then is the selection moved.** `selecting:` is not a
        /// "show me this one" argument - it means the morph the creature is
        /// *already wearing*, and it is also what decides whether the strip
        /// offers the way back to the species' own colouring. Passing the
        /// requested variety in there would tell the sheet the fish is wearing
        /// something it is not, and hand a tank that has never owned a morph a
        /// revert entry with nothing to revert to.
        ///
        /// Every precondition is re-checked here rather than trusted from the
        /// other tab: the entry's CTA is drawn against a live read of the tank,
        /// but a wrist log or a background step delivery can complete that tank
        /// between the render and the tap, and the trip through two reducers is
        /// another window again. A refusal is silent - the user lands on the
        /// Tank tab, which is the honest answer to "put this on my creature"
        /// when the creature has just finished.
        @discardableResult
        public mutating func openMorphOffer(
            species: Species,
            variantID: String,
            using repository: any VariantRepository
        ) -> Bool {
            guard
                let currentTank = tank.currentTank,
                !currentTank.isCompleted,
                currentTank.companionSpecies.id == species.id
            else { return false }

            // Re-derived rather than read: `morphOffers` is resolved by the Tank
            // tab's own load, and a user who launched onto the Gallery tab and
            // browsed straight to a variety has never triggered it - so trusting
            // the stored array would drop the tap on exactly the path this
            // feature exists to serve.
            tank.resolveMorphOffers(using: repository)
            guard tank.morphOffers.contains(where: { $0.id == variantID }) else { return false }

            tank.morphOffer = MorphOfferFeature.State(
                species: currentTank.companionSpecies,
                variants: tank.morphOffers,
                entryPoint: .encyclopedia,
                ownedVariantIDs: Set(currentTank.purchasedMorphs.keys),
                selecting: currentTank.variantID
            )
            tank.morphOffer?.selectedVariantID = variantID
            return tank.morphOffer != nil
        }
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case tank(TankFeature.Action)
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
    }

    @Dependency(\.journeyRepository) var journeyRepository

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(\.tank, action: \.tank, TankFeature.init)
        Reduce { state, action in
            switch action {

            // Tank requested the new-tank flow be opened - push the theme
            // step (see `State.openNewTankFlow` for the preselection and
            // mid-tank rules).
            case .tank(.delegate(.openNewTankFlow)):
                state.openNewTankFlow()
                return .none

            // Theme step Continue → push the journey step. The journey picker
            // is seeded with the theme's canonical default so the Continue
            // button is reachable in one tap; the user can override before
            // confirming.
            case let .path(.element(_, action: .themePicker(.delegate(.themeSelected(theme))))):
                // A pre-seeded species survives only while the committed theme
                // still matches it: the species step lists `species(in: theme)`,
                // so a species from another theme could never be among the rows
                // it would preselect. This is the moment the theme choice is
                // *committed* - tapping a theme cell emits no delegate - so it
                // is the only place the mismatch can be detected.
                if state.pendingPreferredSpecies?.theme != theme {
                    state.pendingPreferredSpecies = nil
                }
                let defaultJourney = journeyRepository.defaultJourney(for: theme)
                state.path.append(.journeyPicker(JourneyPickerFeature.State(
                    theme: theme,
                    selectedJourney: defaultJourney
                )))
                return .none

            // Locked-theme tap → present the paywall on Tank without popping
            // the theme picker. Paywall is a sheet on Tank, so it overlays
            // the pushed theme picker; dismissing it returns the user to the
            // picker with their stack position intact.
            case let .path(.element(_, action: .themePicker(.delegate(.subscribePromptTapped(theme))))):
                // The tapped theme rides the paywall's whole funnel. The picker
                // has always carried it on this delegate and the paywall used to
                // throw it away, which left `theme_picker_locked` as the only
                // event naming the biome - and with no person profiles, nothing
                // could stitch that to the presentation it caused.
                state.tank.presentPaywall(entryPoint: .themeLocked, lockedTheme: theme)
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

            // Locked-journey tap → same paywall flow as locked-theme. v1
            // never exercises this (free users only reach the journey step
            // via Freshwater, where both journeys are free) but kept for
            // forward-compat with v1.1+ premium journeys under free themes.
            case let .path(.element(_, action: .journeyPicker(.delegate(.subscribePromptTapped(journey))))):
                // The journey's own theme, so a locked-journey paywall is
                // comparable with a locked-theme one on the same column. (The
                // journey id is deliberately not carried: this path cannot fire
                // in v1, so a second property for it would be plumbing for a
                // question nobody can ask yet.)
                state.tank.presentPaywall(entryPoint: .journeyLocked, lockedTheme: journey.theme)
                return .none

            // (A successful paywall purchase needs no fan-out here: the
            // pickers gate on @Shared(.iapEntitlements), which the
            // subscription service publishes — they unlock in place.)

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
            // Morph offer tap → present the sheet on Tank, without popping the
            // naming step. Same shape as the locked-theme case above, and for a
            // sharper reason: the sheet spends money, and confirming a tank
            // collapses this whole path, which cancels the in-flight effects of
            // every element removed. A purchase owned by the naming step could
            // therefore be cancelled after StoreKit had already charged.
            case let .path(.element(_, action: .creatureNaming(.delegate(.morphOfferRequested(species, variants))))):
                state.tank.presentMorphOffer(species: species, variants: variants)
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
            // the morph button on a running tank, where the morph is written
            // straight onto `currentTank`. The two never both fire: mid-tank
            // this path is empty, because a tank cannot be started while one is
            // running, and mid-creation there is no active tank to write to.
            case let .tank(.morphOffer(.presented(.delegate(.applied(variantID))))):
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
                guard Self.revealedScreen(surviving: state.path.ids, in: state.path) == .tank else {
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
                let before = Self.revealedScreen(surviving: state.path.ids, in: state.path)
                let after = Self.revealedScreen(surviving: surviving, in: state.path)
                return before == after ? [] : Self.revealCommands(after, tank: state.tank)

            // Confirming a name collapses the whole flow and reveals the tank underneath.
            //
            // The screen only, and deliberately not `revealCommands`: this closure runs
            // before the base reducer, so the tank being revealed has not been created
            // yet and a `tank_viewed` built here would describe the previous creature or
            // none at all. A screen event carries no payload, so it is safe this early.
            // `TankFeature` emits the matching view event from its `tankStarted` delegate,
            // which re-enters the chain once the tank is real.
            case .path(.element(_, action: .creatureNaming(.delegate(.confirmed)))):
                return [.screen(.tank)]

            // The paywall is this feature's to announce rather than Tank's. Both places
            // that open it do so *without popping*, so it always sits over a pushed
            // picker and dismissing it returns the user there - which only the stack can
            // see. Tank still owns its own two sheets, which are reachable only when
            // nothing is pushed.
            // The reveal only. The dismissal EVENT cannot be emitted here, unlike at the
            // other three presentation sites: this stack's paywall lives on `TankFeature`,
            // which is scoped in as an earlier builder element, so it has already run - and
            // its own `.ifLet` has already nil'd `state.tank.paywall` - before this map
            // sees the action. A read here is always nil. `TankFeature` emits it instead,
            // from inside that `.ifLet`.
            // The morph sheet is the same shape and belongs here for the same reason: it
            // too is seated on Tank while the naming step is pushed above, so closing it
            // reveals the picker on one of its two routes and the tank on the other, and
            // only this feature can see which.
            //
            // It was the one sheet on Tank that announced NOTHING on close - not even a
            // screen, which every other reveal in the app does - so `$screen_name` kept
            // reading `morph_offer`, or `paywall` if the user had visited the upsell, for
            // everything that followed. A device log recorded eight events that way in one
            // session, `water_logged` among them.
            case .tank(.paywall(.presented(.delegate(.dismissed)))),
                 .tank(.paywall(.presented(.delegate(.subscribed)))),
                 .tank(.paywall(.dismiss)),
                 .tank(.morphOffer(.presented(.delegate(.dismissed)))),
                 .tank(.morphOffer(.dismiss)):
                return Self.revealCommands(
                    Self.revealedScreen(surviving: state.path.ids, in: state.path),
                    tank: state.tank
                )

            // Applying is the third way the morph sheet closes, and the only one that needs
            // a condition. On a running tank it reveals the tank, exactly as a dismissal
            // does. At the naming step it does NOT reveal the picker: the apply confirms the
            // step, which collapses the whole flow and is already announced by the
            // `creatureNaming(.delegate(.confirmed))` case above. Announcing here too would
            // put a `theme_picker_naming` screen on record for the microseconds between.
            //
            // An empty path IS the running-tank case: the flow is the only thing this stack
            // ever pushes, so nothing is pushed unless a tank is being created.
            case .tank(.morphOffer(.presented(.delegate(.applied)))):
                guard state.path.isEmpty else { return [] }
                return Self.revealCommands(.tank, tank: state.tank)

            default:
                return []
            }
        }
    }
}

extension TankNavigationStackFeature {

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
    static func revealedScreen(surviving ids: some Sequence<StackElementID>,
                               in path: StackState<Path.State>) -> AnalyticsScreen {
        for id in Array(ids).reversed() {
            if let screen = path[id: id]?.analyticsScreen { return screen }
        }
        return .tank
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
        TankNavigationStackFeature.revealedScreen(surviving: path.ids, in: path)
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
            TankView(store: store.scope(\.tank, action: \.tank))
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
    }
}
