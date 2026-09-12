import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Paywall
import SharedUI
import SwiftUI
import TankBackground

/// Root of the Gallery tab - the species collection grid, its progress header,
/// and the "Browse all species" link.
///
/// **A cell is a species, not a creature.** The grid is the bundled catalog
/// grouped by biome (32 species across five themes), joined against the user's
/// archived roster by `SpeciesCollection`. That inversion is the whole point:
/// a roster of what you raised cannot show you what is left to raise, so it has
/// no set to complete and nothing to say about the 29 species behind the
/// paywall. Every species gets a slot from day one; raising one fills it.
///
/// Read-only against `galleryRepository`: writes happen in Tank's archive flow
/// (which mutates `@Shared(.galleryRecords)` directly), never here. State holds
/// the snapshot the repo returned rather than tracking the shared slice live -
/// going through the repository keeps the feature decoupled from the storage
/// strategy and lets tests inject a fixed roster without seeding the App Group
/// container by hand.
///
/// **A snapshot needs invalidating, and for a while nothing did it.** The grid
/// loaded once and kept that roster for the life of the tab, so a creature
/// archived mid-session was missing from the grid and from every count
/// `gallery_viewed` reported until the app was relaunched - a device log showed
/// `records_count: 0` on every open after a tank had demonstrably archived. Two
/// things refresh it now, and they answer different risks: `AppFeature` forwards
/// the tank-completion delegate into `rosterRefreshRequested` so the roster is
/// already current by the time the user reaches this tab, and `tabReappeared` reloads
/// anyway so the grid converges on whatever the slice holds even if some future
/// writer never announces itself. The read is an in-memory `@Shared` fetch, so
/// the second one is close to free.
///
/// **`gallery_viewed` is reported from the resolved load rather than from the
/// arrival**, which is a related defect the refresh does not fix on its own -
/// see `loadResolved`.
///
/// The free-tier 3-creature cap is **not** enforced on this grid. It is a cap on
/// archived creatures, and a species cell that un-collected itself once the cap
/// bit would take back something the user had already earned. Instead the cap
/// surfaces as a header banner here and as a lock veil on the aged-out rows
/// inside a species roster, so `lockedRecordIDs` is computed here and handed
/// down. **A cell tap therefore never opens the paywall for the cap** - only a
/// locked biome does that. A capped creature is routed to the roster that draws
/// its veil, so the cap stays enforced and, more to the point, stays visible.
@Reducer
public struct GalleryListFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        var records: [GalleryRecord]
        /// The bundled species catalog - the grid's slots. Loaded synchronously
        /// on `.onLoad` (it is a pure in-memory read, no effect needed) and
        /// settable directly so snapshot fixtures can render a grid without
        /// running the reducer.
        var catalog: [Species]
        var stats: GalleryStats
        /// App-wide premium entitlement - written only by `SubscriptionService`
        /// implementations (purchase / restore / launch reconcile / renewal
        /// updates); the locked-biome gate reads the same slice every other
        /// premium surface does.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        var isLoading: Bool

        public init() {
            self.records = []
            self.catalog = []
            self.stats = .zero
            self.isLoading = false
        }

        /// The grid: every catalog species, grouped by biome, with the records
        /// that filled it.
        var collection: SpeciesCollection {
            SpeciesCollection.make(catalog: catalog, records: records)
        }

        /// Newest-matured first. The cap reads from this ordering - the first
        /// three creatures are always kept, everything older is locked.
        var sortedRecords: [GalleryRecord] {
            records.sorted { $0.completedAt > $1.completedAt }
        }

        /// Free-tier cap predicate: past 3 archived creatures AND not premium.
        ///
        /// **A count, deliberately, and not `!lockedRecordIDs.isEmpty`.** The
        /// shorter form looks equivalent and is not: a lapsed subscriber with
        /// two creatures both in premium biomes has a non-empty
        /// `lockedRecordIDs`, so it would switch a *cap* banner on for someone
        /// the cap is not biting - reading "0 of 2 kept" when the biome gate is
        /// what withheld them. The two withhold independently, and this
        /// predicate answers for one of them.
        ///
        /// **There used to be a third conjunct, `!lockedRecordIDs.isEmpty`, and
        /// it is gone rather than kept as a guard.** It was added for purchased
        /// morphs back when one was exempt from the cap and spent no kept slot,
        /// so four creatures including a paid-for one had nothing veiled and a
        /// banner reading "4 of 4 creatures kept" would have been nonsense. A
        /// morph now wins a kept slot rather than adding one, so at most three
        /// are ever kept and a roster past the limit always has at least one
        /// locked record - the conjunct could not fire, and a condition that
        /// cannot fire is one nobody can reason about correctly later. Dropping
        /// it also stops this predicate building the locked set at all, which
        /// `capStatus` then rebuilds a line later.
        var freeCapApplies: Bool {
            !entitlement.isPremium && sortedRecords.count > Self.freeCapLimit
        }

        static let freeCapLimit: Int = 3

        /// The species ids whose **cell** the user can open: every catalog
        /// species in an unlocked biome. Keyed by id rather than by a record's
        /// own archived theme so it answers exactly the question `route(for:)`
        /// asks - a species that changed biome after a record was archived is
        /// reachable through the cell the catalog draws today, not the one it
        /// was raised in. `nil` before the catalog loads, which means "no theme
        /// information yet" rather than "nothing is reachable".
        private var reachableSpeciesIDs: Set<String>? {
            guard !catalog.isEmpty else { return nil }
            return Set(catalog.filter { isUnlocked($0.theme) }.map(\.id))
        }

        /// The records a free user has aged out of. Handed to a species roster
        /// so it can veil those rows; empty for a premium user.
        ///
        /// Replaces the old positional `isLocked(atIndex:)`, which only worked
        /// while the grid itself was in `completedAt` order. It no longer is.
        ///
        /// **The kept slots go to creatures the user can actually open.** The cap
        /// and the biome gate are two independent withholdings, and taking the
        /// newest three of the *whole* roster let them stack: a creature already
        /// locked behind its biome would also spend a kept slot, so a free user
        /// whose three newest creatures are premium-biome ones was left with the
        /// banner promising three kept and every reachable row veiled - nothing
        /// readable at all. That is not a contrived shape; it is what the dev
        /// roster has, and what any lapsed subscriber has the day their premium
        /// creatures stop being the ones they can open. Filtering first means the
        /// cap can only ever withhold on its own account.
        /// **A colour morph counts as an ordinary raised creature here.** It
        /// used not to: a creature that ever carried one was exempt from the cap
        /// *and* spent no kept slot, on the reasoning that veiling something
        /// somebody paid $0.99 to commission is a rug-pull landing weeks after
        /// the purchase.
        ///
        /// That reasoning was sound about the creature and wrong about the
        /// product. A morph is $0.99 and buyable on every tank, so a permanent
        /// exemption made a stream of consumables into unlimited gallery - the
        /// headline benefit of a $29.99/yr subscription, bought for a third of
        /// the price and undercutting the thing it is supposed to advertise. The
        /// cap is the free tier's whole conversion lever and it had a hole in it
        /// exactly the width of the cheapest thing in the app.
        ///
        /// **So a morph wins a kept slot rather than adding one.** The cap still
        /// keeps exactly three, which is what closes the hole - no number of
        /// $0.99 purchases enlarges the free gallery - but within those three a
        /// commissioned creature is preferred over a canonical one, so nothing
        /// somebody paid for is veiled until they have bought a fourth. That
        /// keeps almost all of the anti-rug-pull intent at none of the cost.
        ///
        /// A stable partition rather than a sort: `candidates` is already
        /// newest-first and `filter` preserves order, so each group stays in
        /// date order and the two concatenate into "commissioned newest-first,
        /// then canonical newest-first". A comparator would have to re-encode
        /// the date ordering to say the same thing.
        ///
        /// The visible consequence is that **the newest creature is no longer
        /// always kept**: a canonical creature finished yesterday can be veiled
        /// in favour of three morph creatures finished weeks ago. That is the
        /// trade being made rather than a side effect of it.
        var lockedRecordIDs: Set<UUID> {
            guard !entitlement.isPremium else { return [] }
            let reachable = reachableSpeciesIDs
            let candidates = sortedRecords.filter { reachable?.contains($0.species.id) ?? true }
            let kept = (candidates.filter(\.everCarriedMorph)
                + candidates.filter { !$0.everCarriedMorph })
                .prefix(Self.freeCapLimit)
                .map(\.id)
            return Set(sortedRecords.map(\.id)).subtracting(kept)
        }

        /// Non-nil only while the cap is biting: what the header banner states.
        ///
        /// `kept` is counted rather than assumed to be `freeCapLimit`, because a
        /// roster holding fewer than three reachable creatures really does keep
        /// fewer than three - and a banner that overstates what it kept is the
        /// same defect as the stacked gates above, one screen further out.
        var capStatus: GalleryCapStatus? {
            guard freeCapApplies else { return nil }
            let all = sortedRecords.count
            return GalleryCapStatus(kept: all - lockedRecordIDs.count, total: all)
        }

        /// The creatures the roster share card draws: newest first, and only the
        /// ones the gallery actually keeps. Sharing a creature the app has locked
        /// would put content in a post that the user can't reach in the app.
        ///
        /// Reads `lockedRecordIDs` rather than re-deriving "the newest three",
        /// which is what makes it agree with the grid by construction: once the
        /// cap's kept slots stopped being the plain newest three, a card built on
        /// `prefix(3)` would have posted exactly the premium-biome creatures the
        /// user could no longer open. The premium branch is gone with it - a
        /// subscriber has nothing locked, so the filter is already a no-op there.
        var shareableRoster: [RosterShareCreature] {
            // Hoisted: `lockedRecordIDs` is computed, so reading it inside the
            // closure would rebuild the whole set once per record.
            let locked = lockedRecordIDs
            return sortedRecords
                .filter { !locked.contains($0.id) }
                .map {
                    RosterShareCreature(
                        id: $0.id,
                        name: $0.creatureName,
                        species: $0.species,
                        variantID: $0.variantID
                    )
                }
        }

        /// Whether a biome's cells are reachable. Premium biomes open the
        /// paywall instead of a species screen - the same per-theme gate the
        /// Encyclopedia and the theme picker apply, rather than the positional
        /// one the old creature grid used.
        func isUnlocked(_ theme: SpeciesTheme) -> Bool {
            !theme.isPremium || entitlement.isPremium
        }

        /// Where a cell tap goes. Declared once and read by both the reducer and
        /// the analytics closure: they answered the same question separately
        /// before, which is how the free-cap case below came to be handled in
        /// one and not the other.
        enum SpeciesRoute: Equatable {
            case lockedBiome
            case preview
            case roster
        }

        func route(for species: Species) -> SpeciesRoute {
            guard isUnlocked(species.theme) else { return .lockedBiome }
            let records = collection.entry(forSpeciesID: species.id)?.records ?? []
            // Every collected species opens its roster, a raising of one
            // included. Skipping straight to the entry when there was exactly
            // one saved a tap and cost the grid its predictability: two cells
            // that look identical landed on different kinds of screen, and the
            // one that jumped straight through hid the header stating how many
            // times the species has been raised - the fact the roster exists to
            // report. It also made the free cap unrepresentable for that cell,
            // since the veil is drawn on a row, so a capped single creature
            // needed a carve-out routing it back here anyway.
            return records.isEmpty ? .preview : .roster
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// The tab became visible again, so its view event re-fires alongside the screen.
        ///
        /// Without it `$screen` counts tab visits while this feature's `*_viewed` counts app
        /// launches, because `.onLoad` is `@State`-backed and a tab view is never destroyed.
        /// Two denominators for one tab is a trap; this makes them the same number.
        ///
        /// It reloads the roster too, so the counts it reports describe what is on the
        /// grid rather than what was on it when the tab first loaded.
        case tabReappeared
        /// Something outside this tab changed the archived roster - today only Tank's
        /// completion, forwarded by `AppFeature` - so reload it.
        ///
        /// Sent as an action rather than asked for through a `State` helper, matching the
        /// `tabReappeared` forward beside it in `AppFeature`: the nav stack's `gallery`
        /// state is internal to this module, so a parent cannot reach it, and nothing here
        /// needs a value from the caller anyway.
        ///
        /// Silent by design: nobody looked at anything, so there is no view to report.
        /// Its whole job is to land the new creature before the user reaches this tab,
        /// which is what makes `tabReappeared`'s own synchronous report accurate.
        case rosterRefreshRequested
        /// A load landed. `reportsView` says whether somebody was looking when it was
        /// asked for - true for an arrival on this tab, false for a background refresh.
        ///
        /// **The view event is reported from here rather than from the arrival, and the
        /// reason is that the arrival cannot see the roster.** The analytics closure runs
        /// before the base reducer, so `.onLoad` reported the counts the *previous* load
        /// left behind - zero on a cold open, for every user, whatever their gallery held.
        /// A device log caught it plainly: `records_count: 0, free_cap_applies: false`
        /// followed two events later by `gallery_species_tapped { raised_count: 6 }`, with
        /// the next report reading 54 species and the cap applying. `free_cap_applies` is a
        /// conversion flag, so it read false for every capped free user on the one
        /// impression that opens their session.
        case loadResolved(records: [GalleryRecord], stats: GalleryStats, reportsView: Bool)
        /// One cell tap. The reducer resolves where it goes - paywall, species
        /// preview, a single creature, or that species' roster - so the routing
        /// rule is unit-testable rather than living in the view.
        case speciesTapped(Species)
        case capBannerTapped
        case browseSpeciesTapped
        /// Share the whole roster as one card (the Gallery toolbar). Per-creature
        /// portraits are shared from a species roster row or the entry screen -
        /// a species cell can stand for several creatures, so it has no single
        /// portrait to offer.
        case shareRosterTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Collected: the roster of every creature raised of this species,
        /// however many that is.
        case openSpeciesRoster(Species)
        /// None yet: the species page, framed as something to go and raise.
        case openSpeciesPreview(Species)
        case openEncyclopedia
        /// Carries its own entry point rather than letting the stack assume
        /// one - the Gallery now opens the paywall for two different reasons,
        /// and a surface that mislabels itself makes the conversion numbers lie.
        ///
        /// `lockedSpecies` is the creature that did the gating, which only the
        /// locked-cell tap has. It rides the paywall's whole funnel beside the
        /// entry point - as does its biome, which the paywall reads off it - so
        /// "which creature sells" and "which biome sells" are breakdowns rather
        /// than a join onto `gallery_locked_biome_tapped` that nothing can run:
        /// the two events share no person, because analytics carries no
        /// profiles. `nil` on the free-cap tap, which is gated by a count of
        /// creatures rather than by any one of them.
        ///
        /// The species carries both, rather than a species and a theme side by
        /// side, because `Species.theme` already answers the second - and two
        /// parameters could disagree where one cannot.
        case requestPaywall(PaywallEntryPoint, lockedSpecies: Species?)
    }

    @Dependency(\.galleryRepository)      var galleryRepository
    @Dependency(\.galleryStatsRepository) var galleryStatsRepository
    @Dependency(\.speciesRepository)      var speciesRepository
    @Dependency(\.sharingService)         var sharingService

    /// Pull the roster and the lifetime stats. Shared by the first load and every
    /// refresh so the two can never read different sources.
    private func reloadEffect(reportsView: Bool) -> Effect<Action> {
        .run { [galleryRepository, galleryStatsRepository] send in
            async let records = galleryRepository.records()
            async let stats = galleryStatsRepository.loadStats()
            await send(.loadResolved(records: records, stats: stats, reportsView: reportsView))
        }
    }

    /// `gallery_viewed`'s payload, shared by every route onto the grid - a load resolving,
    /// a pop to the root, a sheet closing over it - so none of them can describe the same
    /// screen differently.
    static func viewedProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        [
            .recordsCount:     .int(state.sortedRecords.count),
            .speciesCollected: .int(state.collection.speciesCollected),
            .freeCapApplies:   .bool(state.freeCapApplies),
            .isPremium:        .bool(state.entitlement.isPremium),
        ]
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            // Both reload, and neither flips `isLoading`: the grid already has a
            // roster to draw, so a spinner over it would be a flash of nothing
            // in exchange for no information.
            //
            // Only one of them owes a view event. A tab return is somebody arriving; a
            // roster refresh is Tank telling this feature the archive changed under it,
            // with nobody on this tab at all.
            case .tabReappeared:
                return reloadEffect(reportsView: true)

            case .rosterRefreshRequested:
                return reloadEffect(reportsView: false)

            case .onLoad:
                state.isLoading = true
                // The catalog is a bundled in-memory read, so it lands
                // synchronously and the grid draws its slots on the first frame
                // even while the roster is still resolving.
                state.catalog = speciesRepository.allSpecies()
                return reloadEffect(reportsView: true)

            case let .loadResolved(records, stats, _):
                state.records = records
                state.stats = stats
                state.isLoading = false
                return .none

            case let .speciesTapped(species):
                switch state.route(for: species) {
                case .lockedBiome:
                    return .send(.delegate(.requestPaywall(
                        .galleryLockedBiome,
                        lockedSpecies: species
                    )))
                case .preview:
                    return .send(.delegate(.openSpeciesPreview(species)))
                case .roster:
                    return .send(.delegate(.openSpeciesRoster(species)))
                }

            case .capBannerTapped:
                return .send(.delegate(.requestPaywall(.galleryFreeCap, lockedSpecies: nil)))

            case .browseSpeciesTapped:
                return .send(.delegate(.openEncyclopedia))

            case .shareRosterTapped:
                // Nothing to show off yet - an empty roster card would just be
                // a big "0", so the toolbar button is hidden in that state and
                // this is a defensive no-op.
                let roster = state.shareableRoster
                guard !roster.isEmpty else { return .none }
                return .run { [sharingService, total = roster.count] _ in
                    await sharingService.share(.creatureRoster(creatures: roster, total: total))
                }

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            // The screen only. The view event follows from `loadResolved`, once there is
            // a roster to describe - see the note on that action.
            case .onLoad:
                return [.screen(.gallery)]

            // The settled report, built from the payload rather than from `state`: this
            // closure runs before the base reducer, so the records it is about to seat are
            // in the action and nowhere else yet.
            case let .loadResolved(records, _, reportsView):
                guard reportsView else { return [] }
                var settled = state
                settled.records = records
                return [.track(.init(id: .galleryViewed, properties: Self.viewedProperties(state: settled)))]

            case let .speciesTapped(species):
                // A locked-biome tap reports itself as one: folding it into
                // `gallery_species_tapped` would make the browse funnel count
                // taps that never reached a species. Every other route does
                // reach one, including a capped creature's roster.
                if case .lockedBiome = state.route(for: species) {
                    return [.track(.init(
                        id: .galleryLockedBiomeTapped,
                        properties: [
                            .theme:     .string(species.theme.analyticsName),
                            .speciesId: .string(species.id),
                        ]
                    ))]
                }
                let raised = state.collection.entry(forSpeciesID: species.id)?.raisedCount ?? 0
                return [.track(.init(
                    id: .gallerySpeciesTapped,
                    properties: [
                        .speciesId:   .string(species.id),
                        .theme:       .string(species.theme.analyticsName),
                        .isCollected: .bool(raised > 0),
                        .raisedCount: .int(raised),
                    ]
                ))]

            case .capBannerTapped:
                return [.track(.init(id: .galleryCapBannerTapped))]

            case .browseSpeciesTapped:
                return [.track(.init(id: .galleryBrowseSpeciesTapped))]

            case .shareRosterTapped:
                let roster = state.shareableRoster
                guard !roster.isEmpty else { return [] }
                // Roster size + tier: the free cap means a free user's card is
                // always 3, so the two together say whether the cap is what's
                // bounding the share.
                return [.track(.init(
                    id: .galleryRosterShareTapped,
                    properties: [
                        .creatureCount: .int(roster.count),
                        .isPremium:     .bool(state.entitlement.isPremium),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct GalleryListView: View {

    @Bindable var store: StoreOf<GalleryListFeature>

    public init(store: StoreOf<GalleryListFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            GalleryListContent(store: store)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
        }
        // Ambient "Open Water" backdrop behind the whole grid. Mounted on the
        // ScrollView (not the content) so it fills the viewport and stays put
        // while the grid scrolls over it. `sceneOverlayBackdrop(brightInLightMode:)`
        // is applied outermost so both the scrolling content AND the navigation
        // title read the same brightness signal - dark chrome in Light mode over
        // the bright scene, white in Dark mode over the deep scene.
        .background {
            GalleryBackground()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier(AccessibilityID.Gallery.root)
        .navigationTitle(Text("Gallery.Title", bundle: .module))
        .toolbar {
            // The encyclopedia. It used to be a row beneath the grid, which put
            // it under 32 cells and five section headers - a destination the
            // user had to scroll past everything to find, on a screen whose
            // whole job is browsing. Declared before the share button so share
            // keeps the trailing edge it has always had.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.send(.browseSpeciesTapped)
                } label: {
                    Image(systemName: "books.vertical")
                }
                .accessibilityLabel(Text("Gallery.BrowseAllSpecies.Title", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Gallery.browseAllSpecies)
            }

            // Share the whole roster as one card. Hidden on an empty gallery -
            // "0 creatures raised" is not a post, and an affordance that renders
            // nothing is worse than no affordance.
            if !store.sortedRecords.isEmpty {
                // Adjacent toolbar items share one glass background, which drew
                // these two as a single capsule with two glyphs in it - they read
                // as one control. The spacer splits the group so each gets its
                // own, which is what says they go to different places. It lives
                // inside this branch so an empty gallery doesn't leave a gap
                // trailing off a lone button.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.shareRosterTapped)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Gallery.CTA.ShareRoster", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Gallery.shareRoster)
                }
            }
        }
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(brightInLightMode: true)
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical content stack of the gallery - extracted from
/// `GalleryListView` so snapshot tests can render it via
/// `.image(layout: .sizeThatFits)` without `ScrollView`'s lack of intrinsic
/// content size getting in the way. Marked `internal` so
/// `@testable import Gallery` exposes it to the test target.
struct GalleryListContent: View {

    @Bindable var store: StoreOf<GalleryListFeature>

    var body: some View {
        let collection = store.collection

        return VStack(spacing: 24) {
            GalleryHeaderView(
                collection: collection,
                creaturesRaised: store.sortedRecords.count,
                daysActive: store.stats.daysActiveCount,
                isPremium: store.entitlement.isPremium,
                capStatus: store.state.capStatus,
                onCapBannerTap: { store.send(.capBannerTapped) }
            )

            // The grid is never empty now - it always draws all 32 slots - so
            // the first-run copy is a line above it rather than a replacement
            // for it.
            if collection.hasNoCreatures {
                GalleryEmptyStateView()
                    .accessibilityIdentifier(AccessibilityID.Gallery.emptyState)
            }

            ForEach(collection.sections) { section in
                GallerySectionView(
                    section: section,
                    isUnlocked: store.state.isUnlocked(section.theme),
                    onSpeciesTap: { store.send(.speciesTapped($0)) }
                )
            }

        }
    }
}

// MARK: - Background

/// The Gallery tab's ambient "Open Water" backdrop - a theme-neutral ocean-blue
/// water column (calm rising bubbles + a soft downwelling light shaft) that
/// follows system luminance: pale sunlit blue in Light so dark captions read,
/// deep ocean navy in Dark so white captions read.
///
/// Deliberately none of the seventeen journeys, and distinct from the empty-tank
/// "Still Water" scene. The gallery holds species from every theme and each cell
/// already carries its own biome tint, so the backdrop belongs to no single
/// biome - a clean neutral blue lets the theme-tinted cells sit on top without
/// competing, and only breathes through the grid gaps + behind the glass pills.
///
/// Store-less and render-only. There is no live "steps" metric here, so a low
/// constant `progress` keeps the drift a gentle ambience rather than a journey
/// current; Reduce Motion drops the current and clamps particle density inside
/// `TankBackgroundView`. Because it observes `accessibilityReduceMotion` in the
/// view and mutates no reducer state, there's no unit/snapshot surface for the
/// motion path - verify it manually with Reduce Motion toggled.
struct GalleryBackground: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Open Water gradient stops (top to bottom), Light + Dark variants in
    /// SharedUI's asset catalog.
    private static let palette: [Color] = (1...4).map {
        Color("Scene.OpenWater.Stop\($0)", bundle: .sharedUI)
    }

    var body: some View {
        TankBackgroundView(
            palette: Self.palette,
            // Calm, slow rising bubbles - the same particle behaviour as the
            // empty-tank "Still Water" scene (low density, slow drift), rather
            // than the busier falling marine-snow.
            // Density rides the unified ramp at this screen's fixed progress; only
            // speed is trimmed, because this is not a tank and a full tank's pace
            // behind static content reads as restless.
            particle: ParticleConfig(kind: .bubbles, speed: 0.2),
            lightRays: .twilight,
            // Gentle drift current - no live "steps" metric here, so a low
            // constant matching the empty tank's.
            progress: 0.45,
            reduceMotion: reduceMotion
        )
    }
}
