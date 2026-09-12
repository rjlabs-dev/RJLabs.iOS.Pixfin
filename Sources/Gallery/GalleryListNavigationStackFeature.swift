import Analytics
import ComposableArchitecture
import Encyclopedia
import Foundation
import Models
import Paywall
import SwiftUI

/// Navigation host for the Gallery tab: the collection grid at the root, with
/// the species roster, the archived-creature entry, the encyclopedia and the
/// species detail pushed on top, and the paywall presented as a sheet.
///
/// Nothing below the root builds its own `NavigationStack` - nesting two trips
/// `AnyNavigationPath.Error.comparisonTypeMismatch` at runtime - so every
/// pushed screen relies on the system back chevron this stack draws.
@Reducer
public struct GalleryListNavigationStackFeature {

    public init() {}

    @Reducer
    public enum Path {
        case entryDetails(GalleryEntryFeature)
        case speciesRoster(SpeciesRosterFeature)
        case encyclopedia(EncyclopediaFeature)
        case speciesDetail(SpeciesDetailFeature)
        /// One colour morph's entry, pushed from a Varieties row on either of
        /// the two screens above that draw one. Both push the same destination
        /// on purpose: the rows are identical, so a tap on one has to land in
        /// the same place as a tap on the other.
        case morphDetail(MorphDetailFeature)
    }

    @ObservableState
    public struct State: Equatable {
        var path = StackState<Path.State>()
        var gallery = GalleryListFeature.State()
        @Presents var paywall: PaywallFeature.State?

        public init() {}
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case gallery(GalleryListFeature.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case delegate(Delegate)
        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on a
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        /// This tab came back on screen, so whatever it is showing re-reports itself.
        ///
        /// Routed here rather than decided in `AppFeature`, because a tab keeps its
        /// navigation stack while it is away: returning to one mid-flow reveals a pushed
        /// roster or entry, not the grid, and only this feature can see which. `AppFeature` announces
        /// the `$screen` for both cases already, so this adds the view event and nothing
        /// else.
        ///
        /// The pushed half was missing at first, and the asymmetry was documented as
        /// deliberate. It stopped being defensible once a *pop* onto a pushed destination
        /// re-reported: a reveal is a reveal, and a screen that announces itself without
        /// reporting itself leaves two counts that should be one.
        ///
        /// This stack's destinations are browse surfaces, which is what makes that the right
        /// answer here. The Tank stack's twin deliberately stops at the screen, because its
        /// four are funnel steps and re-reporting one inflates the funnel.
        case tabReappeared
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// A pushed species detail asked for this species to star the user's
        /// next tank. The Gallery cannot start a tank - the new-tank flow lives
        /// on another tab - so this rides up to `AppFeature`, which owns
        /// cross-tab routing.
        case raiseSpeciesRequested(Species)
        /// A pushed morph entry asked for this variety to go on the creature in
        /// the running tank. The Gallery cannot apply one - the offer sheet is
        /// owned by Tank, because a purchase has to outlive the screen that
        /// started it - so this rides up to `AppFeature`, which owns cross-tab
        /// routing.
        case wearMorphRequested(species: Species, variantID: String)
    }

    public var body: some ReducerOf<Self> {
        Scope(\.gallery, action: \.gallery, GalleryListFeature.init)

        Reduce { state, action in
            switch action {

            // MARK: Grid taps

            case let .gallery(.delegate(.openSpeciesRoster(species))):
                let entry = state.gallery.collection.entry(forSpeciesID: species.id)
                state.path.append(.speciesRoster(SpeciesRosterFeature.State(
                    species: species,
                    records: entry?.records ?? [],
                    // The gallery root owns the whole roster's ordering, so it
                    // is the only place the free cap can be resolved; the
                    // species screen just renders the answer.
                    lockedRecordIDs: state.gallery.lockedRecordIDs
                )))
                return .none

            case let .gallery(.delegate(.openSpeciesPreview(species))):
                state.path.append(.speciesDetail(SpeciesDetailFeature.State(species: species)))
                return .none

            case .gallery(.delegate(.openEncyclopedia)):
                state.path.append(.encyclopedia(EncyclopediaFeature.State()))
                return .none

            case let .gallery(.delegate(.requestPaywall(entryPoint, lockedSpecies))):
                // The biome is read off the species rather than threaded beside
                // it: one value cannot disagree with itself.
                state.paywall = PaywallFeature.State(
                    entryPoint: entryPoint,
                    lockedTheme: lockedSpecies?.theme,
                    lockedSpecies: lockedSpecies
                )
                return .none

            case .gallery:
                return .none

            // MARK: Pushed screens

            // No `entryDetails` dismissal case, deliberately: that screen carries no
            // close affordance, so the system back chevron pops it and `.forEach`
            // tears the element down with no reducer round trip.

            case let .path(.element(_, action: .speciesRoster(.delegate(.openEntry(record))))):
                state.path.append(.entryDetails(GalleryEntryFeature.State(record: record)))
                return .none

            case let .path(.element(_, action: .speciesRoster(.delegate(.requestPaywall(entryPoint))))):
                state.paywall = PaywallFeature.State(entryPoint: entryPoint)
                return .none

            case let .path(.element(_, action: .encyclopedia(.delegate(.speciesSelected(species))))):
                state.path.append(.speciesDetail(SpeciesDetailFeature.State(species: species)))
                return .none

            case let .path(.element(_, action: .encyclopedia(.delegate(.subscribePromptTapped(theme))))):
                // The locked section's own theme, which this delegate has always
                // carried and the paywall used to drop on the floor.
                state.paywall = PaywallFeature.State(
                    entryPoint: .encyclopediaLocked,
                    lockedTheme: theme
                )
                return .none

            // The species detail's "raise this one next" CTA. Pop just that
            // element on the way out: the user is done with it, and returning
            // to a CTA that now reads "you have a tank going" is a dead end.
            // Whatever it was pushed from - the encyclopedia catalog, or the
            // grid - stays below, so the browse position survives the tab jump.
            case let .path(.element(id, action: .speciesDetail(.delegate(.raiseNextRequested(species))))):
                state.path.pop(from: id)
                return .send(.delegate(.raiseSpeciesRequested(species)))

            // A Varieties row, from either screen that draws one. Nothing is
            // popped: unlike "raise this one next", coming back to a variety
            // entry is not a dead end - it re-reads the tank live, so it simply
            // says something different once the morph is on.
            case let .path(.element(_, action: .speciesDetail(.delegate(.varietySelected(species, variant))))):
                state.path.append(.morphDetail(MorphDetailFeature.State(species: species, variant: variant)))
                return .none

            case let .path(.element(_, action: .entryDetails(.delegate(.varietySelected(species, variant))))):
                state.path.append(.morphDetail(MorphDetailFeature.State(species: species, variant: variant)))
                return .none

            // The morph entry's "Use" CTA. Left standing rather than popped, for
            // the reason above - and because the sheet it opens can be dismissed
            // without buying, in which case popping would have destroyed the page
            // the user was reading for nothing.
            case let .path(.element(_, action: .morphDetail(.delegate(.wearRequested(species, variantID))))):
                return .send(.delegate(.wearMorphRequested(species: species, variantID: variantID)))

            // Tapping back reveals whatever is under the popped screen, and a pushed
            // destination has to re-report itself: the stack announces the screen (only it
            // can see what was revealed) while the payload belongs to the destination.
            //
            // Reads the *pre-base* path deliberately - `forEach` pops afterwards, so the
            // element being popped is still here and the surviving prefix is knowable.
            case let .path(.popFrom(id)):
                return Self.reappearedEffect(
                    surviving: Self.idsSurviving(popFrom: id, in: state.path),
                    in: state.path
                )

            case .path:
                return .none

            // MARK: Paywall

            // A successful purchase needs no fan-out: `SubscriptionService` has
            // already published the new entitlement to `@Shared(.iapEntitlements)`,
            // which every gate on this tab reads, so the grid unlocks in place.
            case .paywall(.presented(.delegate(.subscribed))):
                state.paywall = nil
                return .send(.screenReappeared)

            case .paywall(.presented(.delegate(.dismissed))), .paywall(.dismiss):
                state.paywall = nil
                return .send(.screenReappeared)

            case .screenReappeared:
                return Self.reappearedEffect(surviving: Array(state.path.ids), in: state.path)

            // Root or pushed - the stack is the only thing that knows which. Unlike
            // `screenReappeared` this announces no screen of its own: `AppFeature` has
            // already done that for the tab.
            case .tabReappeared:
                guard Self.revealedScreen(surviving: state.path.ids, in: state.path) != .gallery else {
                    return .send(.gallery(.tabReappeared))
                }
                return Self.reappearedEffect(surviving: Array(state.path.ids), in: state.path)

            case .paywall:
                return .none

            case .delegate:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        .analytics { state, action in
            switch action {

            // A sheet closing reveals the gallery again, so announce it again.
            //
            // PostHog derives `$screen_name` from the most recent `$screen` event and stamps
            // it onto everything that follows, so without this every event recorded after the
            // paywall closes is attributed to the paywall. That is not theoretical: three
            // `settings_*` events from the App Review session on 2026-08-30 arrived carrying
            // `screen: paywall`, minutes after the paywall had gone.
            //
            // This is the one presenter that needed a closure of its own. `.screen(.gallery)`
            // is announced by `GalleryListFeature`, but the paywall is presented here, so
            // there was nothing on this feature to extend - which is exactly why the gap was
            // easy to miss. The cases mirror the ones the reducer nils the presentation on,
            // plus `.dismiss` for the interactive swipe; keep the two lists in step.
            // The gesture path for the paywall. `.closeTapped` covers the ✕; a swipe-down
            // never reaches the paywall at all, so without this every swipe was an
            // impression with no dismissal. Read from pre-base state, where the sheet is
            // still present, and emitted ahead of the reveal so it lands while
            // `$screen_name` still reads `paywall`.
            case .paywall(.dismiss):
                guard let paywall = state.paywall else { return [] }
                return [PaywallFeature.dismissedCommand(state: paywall)]

            case .screenReappeared:
                // Not necessarily the grid: the free-cap banner opens this from the root,
                // but a capped row opens it from a pushed species roster, and dismissing
                // returns to whichever was underneath.
                return Self.revealCommands(
                    Self.revealedScreen(surviving: state.path.ids, in: state.path),
                    gallery: state.gallery
                )

            // Tapping back reveals whatever is under the popped screen. Pushes need no
            // equivalent: a freshly pushed destination announces itself on its own load.
            case let .path(.popFrom(id)):
                // Announce only when the pop actually changes the screen. Popping a
                // destination that never announced one displaces nothing, so re-announcing
                // the screen already showing just double counts it - which is what browsing
                // the encyclopedia did, once per species opened.
                let surviving = Self.idsSurviving(popFrom: id, in: state.path)
                let before = Self.revealedScreen(surviving: state.path.ids, in: state.path)
                let after = Self.revealedScreen(surviving: surviving, in: state.path)
                return before == after ? [] : Self.revealCommands(after, gallery: state.gallery)

            default:
                return []
            }
        }
    }
}

extension GalleryListNavigationStackFeature {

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
        return .gallery
    }

    /// The commands for revealing `screen`: the screen always, plus the tab root's own
    /// view event when the screen revealed IS the root.
    ///
    /// `gallery_viewed` has to mean the same thing however the grid came back - a tab
    /// switch, a sheet closing, a pop - or its count can't be read against `$screen`,
    /// which fires on every one of them. A pushed destination is left to announce itself;
    /// re-reporting one from here would mean rebuilding its payload in a feature that
    /// doesn't own it.
    static func revealCommands(_ screen: AnalyticsScreen,
                               gallery: GalleryListFeature.State) -> [AnalyticsCommand] {
        guard screen == .gallery else { return [.screen(screen)] }
        return [
            .screen(screen),
            .track(.init(
                id: .galleryViewed,
                properties: GalleryListFeature.viewedProperties(state: gallery)
            )),
        ]
    }

    /// Tell the destination a pop or a dismissal just revealed to re-report its view event.
    ///
    /// Without it the screen and the view event stop counting the same thing for a pushed
    /// destination: a device log showed four `screen: encyclopedia` against one
    /// `encyclopedia_catalog_viewed`, because opening three species entries revealed the
    /// catalog three more times on the way back.
    ///
    /// **Every destination that can be revealed rather than freshly pushed belongs here,
    /// and the set grows whenever something gains a screen pushed on top of it.** This
    /// covered only the two lists at first, on the reasoning that nothing was pushed above
    /// an entry - and the colour-morph entry then made that false for both of them at
    /// once, since it is pushed from the Varieties list that the species entry and the
    /// archived-creature entry both draw. A later device log showed the same drift arrive
    /// on the species side: nine `screen: species_detail` against five
    /// `species_detail_viewed`, the difference being four morph entries backed out of.
    ///
    /// The switch being exhaustive is what makes a NEW destination safe - it will not
    /// compile until it is placed - but it says nothing about an existing one gaining a
    /// route that reveals it. That is the case to watch: `morphDetail` compiled cleanly
    /// into the no-report bucket while silently breaking the two destinations below it.
    ///
    /// **Every destination here re-reports, and `morphDetail` was the last exception.**
    /// It sat in the no-report bucket on the reasoning that it is the only entry with
    /// nothing pushed above it, which is true about *pops* and false about reveals: a tab
    /// return announces `currentScreen`, which walks to the DEEPEST destination, so parking
    /// on a morph entry and coming back to the tab announced the screen with no impression
    /// behind it. A device log caught it at two `screen(morph_detail)` against one
    /// `morph_detail_viewed`, and that event is the denominator for
    /// `encyclopedia_wear_morph_tapped`, so the browse-to-wear rate read high.
    ///
    /// The rule that replaces the reasoning: **"nothing can be pushed above it" is not a
    /// reason to skip the re-report.** A reveal is any way a destination comes back, and
    /// this stack has three of them - a pop, a sheet dismissal, and a tab return.
    static func reappearedEffect(surviving ids: [StackElementID],
                                 in path: StackState<Path.State>) -> Effect<Action> {
        guard let id = ids.last, let destination = path[id: id] else { return .none }
        switch destination {
        case .encyclopedia:
            return .send(.path(.element(id: id, action: .encyclopedia(.screenReappeared))))
        case .speciesRoster:
            return .send(.path(.element(id: id, action: .speciesRoster(.screenReappeared))))
        case .speciesDetail:
            return .send(.path(.element(id: id, action: .speciesDetail(.screenReappeared))))
        case .entryDetails:
            return .send(.path(.element(id: id, action: .entryDetails(.screenReappeared))))
        case .morphDetail:
            return .send(.path(.element(id: id, action: .morphDetail(.screenReappeared))))
        }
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

extension GalleryListNavigationStackFeature.State {

    /// The screen this tab is currently showing: the top of its navigation stack, or the
    /// root when nothing is pushed.
    ///
    /// Exposed for the tab bar. Switching tabs reveals a screen exactly as a pop does, and
    /// a tab keeps its stack while it is away - so coming back to a tab mid-flow reveals
    /// the pushed screen, not the root. `AppFeature` cannot work that out for itself, and
    /// guessing the root is wrong in precisely the case the user was in the middle of
    /// something.
    public var currentScreen: AnalyticsScreen {
        GalleryListNavigationStackFeature.revealedScreen(surviving: path.ids, in: path)
    }
}

extension GalleryListNavigationStackFeature.Path.State {

    /// The screen this destination announces for itself when pushed, so a pop back to it
    /// can announce the same one. `nil` for a destination that announces none.
    var analyticsScreen: AnalyticsScreen? {
        switch self {
        case .entryDetails:  return .galleryEntry
        case .speciesRoster: return .gallerySpeciesRoster
        case .encyclopedia:  return .encyclopedia
        case .speciesDetail: return .speciesDetail
        case .morphDetail:   return .morphDetail
        }
    }
}

extension GalleryListNavigationStackFeature.Path.State: Hashable {}

// MARK: - View

public struct GalleryListNavigationStack: View {

    @Bindable var store: StoreOf<GalleryListNavigationStackFeature>

    public init(store: StoreOf<GalleryListNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(\.path, action: \.path)) {
            GalleryListView(store: store.scope(\.gallery, action: \.gallery))
        } destination: { store in
            switch store.case {
            case let .entryDetails(entryStore):
                GalleryEntryView(store: entryStore)
            case let .speciesRoster(rosterStore):
                SpeciesRosterView(store: rosterStore)
            case let .encyclopedia(encyclopediaStore):
                EncyclopediaView(store: encyclopediaStore)
            case let .speciesDetail(detailStore):
                SpeciesDetailView(store: detailStore)
            case let .morphDetail(morphStore):
                MorphDetailView(store: morphStore)
            }
        }
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { paywallStore in
            PaywallView(store: paywallStore)
        }
    }
}
