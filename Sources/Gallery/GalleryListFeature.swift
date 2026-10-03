import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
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
/// no set to complete. Every species gets a slot from day one; raising one
/// fills it.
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
/// **Nothing here is locked.** The grid used to lock the four paid biomes and
/// cap a free user's roster at three creatures, with a banner and a veil on the
/// aged-out rows. The hard paywall is the only paywall now: anyone who can see
/// this tab has every biome and every creature they raised, so every cell opens
/// and every row reads.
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
        /// updates). Read for analytics only, where `is_premium` means the
        /// standing tier: nothing on this tab is gated on it.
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

        /// Newest-matured first, matching every other record ordering in the app.
        var sortedRecords: [GalleryRecord] {
            records.sorted { $0.completedAt > $1.completedAt }
        }

        /// The creatures the roster share card draws: every one the user has
        /// raised, newest first.
        var shareableRoster: [RosterShareCreature] {
            sortedRecords.map {
                RosterShareCreature(
                    id: $0.id,
                    name: $0.creatureName,
                    species: $0.species,
                    variantID: $0.variantID
                )
            }
        }

        /// Where a cell tap goes.
        enum SpeciesRoute: Equatable {
            case preview
            case roster
        }

        func route(for species: Species) -> SpeciesRoute {
            let records = collection.entry(forSpeciesID: species.id)?.records ?? []
            // Every collected species opens its roster, a raising of one
            // included. Skipping straight to the entry when there was exactly
            // one saved a tap and cost the grid its predictability: two cells
            // that look identical landed on different kinds of screen, and the
            // one that jumped straight through hid the header stating how many
            // times the species has been raised - the fact the roster exists to
            // report.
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
        /// A device log caught it plainly: `records_count: 0` followed two events later by
        /// `gallery_species_tapped { raised_count: 6 }`, with the next report reading 54
        /// species.
        case loadResolved(records: [GalleryRecord], stats: GalleryStats, reportsView: Bool)
        /// One cell tap. The reducer resolves where it goes - the species preview
        /// or that species' roster - so the routing rule is unit-testable rather
        /// than living in the view.
        case speciesTapped(Species)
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
                case .preview:
                    return .send(.delegate(.openSpeciesPreview(species)))
                case .roster:
                    return .send(.delegate(.openSpeciesRoster(species)))
                }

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

            case .browseSpeciesTapped:
                return [.track(.init(id: .galleryBrowseSpeciesTapped))]

            case .shareRosterTapped:
                let roster = state.shareableRoster
                guard !roster.isEmpty else { return [] }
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
                #if DEBUG && os(iOS)
                // The App Store preview's Gallery take: the grid scrolls itself, top to
                // bottom, on the take's own time.
                .scrollsByItself(
                    VideoShot.launched == .galleryScroll,
                    after: VideoShot.galleryScrollHold,
                    over: VideoShot.galleryScrollSeconds
                )
                #endif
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
        #if DEBUG
        // A take recorded in slow motion (`TimeScale`) slows what animates here
        // with everything else - here rather than above the tab view, where it
        // would stop it animating.
        .timeScaledAnimations()
        #endif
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
                daysActive: store.stats.daysActiveCount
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
/// Store-less and render-only. Its bubbles are drawn at the standard density
/// and pace every journey uses; Reduce Motion thins them inside
/// `TankBackgroundView`. Because it observes `accessibilityReduceMotion` in the
/// view and mutates no reducer state, there's no unit/snapshot surface for the
/// motion path - verify it manually with Reduce Motion toggled.
struct GalleryBackground: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Open Water's stops (Light + Dark variants in SharedUI's asset catalog), its
        // calm rising bubbles at the standard density and pace, and its soft light
        // shaft, from the one definition the App Store backgrounds read too.
        let scene = AmbientScene.openWater
        return TankBackgroundView(
            palette: scene.palette,
            particle: scene.particle,
            lightRays: scene.lightRays,
            reduceMotion: reduceMotion
        )
    }
}
