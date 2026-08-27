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
/// the snapshot the repo returned on `.onLoad` rather than tracking the shared
/// slice live - going through the repository keeps the feature decoupled from
/// the storage strategy and lets tests inject a fixed roster without seeding the
/// App Group container by hand.
///
/// The free-tier 3-creature cap is **not** enforced on this grid. It is a cap on
/// archived creatures, and a species cell that un-collected itself once the cap
/// bit would take back something the user had already earned. Instead the cap
/// surfaces as a header banner here and as a lock veil on the extra rows inside
/// a species roster, so `lockedRecordIDs` is computed here and handed down.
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
        var freeCapApplies: Bool {
            !entitlement.isPremium && sortedRecords.count > Self.freeCapLimit
        }

        static let freeCapLimit: Int = 3

        /// The records a free user has aged out of. Handed to a species roster
        /// so it can veil those rows; empty for a premium user.
        ///
        /// Replaces the old positional `isLocked(atIndex:)`, which only worked
        /// while the grid itself was in `completedAt` order. It no longer is.
        var lockedRecordIDs: Set<UUID> {
            guard !entitlement.isPremium else { return [] }
            return Set(sortedRecords.dropFirst(Self.freeCapLimit).map(\.id))
        }

        /// Non-nil only while the cap is biting: what the header banner states.
        var capStatus: GalleryCapStatus? {
            guard freeCapApplies else { return nil }
            return GalleryCapStatus(kept: Self.freeCapLimit, total: sortedRecords.count)
        }

        /// The creatures the roster share card draws: newest first, and for a
        /// free user only the three the gallery actually keeps. Sharing a
        /// creature the app has locked would put content in a post that the
        /// user can't reach in the app.
        var shareableRoster: [RosterShareCreature] {
            let visible = entitlement.isPremium
                ? sortedRecords
                : Array(sortedRecords.prefix(Self.freeCapLimit))
            return visible.map {
                RosterShareCreature(id: $0.id, name: $0.creatureName, species: $0.species)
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
            case cappedCreature
            case preview
            case entry(GalleryRecord)
            case roster
        }

        func route(for species: Species) -> SpeciesRoute {
            guard isUnlocked(species.theme) else { return .lockedBiome }
            let records = collection.entry(forSpeciesID: species.id)?.records ?? []
            switch records.count {
            case 0:
                return .preview
            case 1:
                // A species raised once has no roster to show the cap veil on,
                // so the gate has to happen here or a capped creature would be
                // readable by tapping its cell - which is the whole thing the
                // cap withholds. Two or more fall through to the roster, which
                // veils the aged-out rows individually.
                let record = records[0]
                return lockedRecordIDs.contains(record.id) ? .cappedCreature : .entry(record)
            default:
                return .roster
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case loadResolved(records: [GalleryRecord], stats: GalleryStats)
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
        /// Exactly one creature of this species: skip the roster and go
        /// straight to it.
        case openEntry(GalleryRecord)
        /// Two or more: the roster screen picks between them.
        case openSpeciesRoster(Species)
        /// None yet: the species page, framed as something to go and raise.
        case openSpeciesPreview(Species)
        case openEncyclopedia
        /// Carries its own entry point rather than letting the stack assume
        /// one - the Gallery now opens the paywall for two different reasons,
        /// and a surface that mislabels itself makes the conversion numbers lie.
        case requestPaywall(PaywallEntryPoint)
    }

    @Dependency(\.galleryRepository)      var galleryRepository
    @Dependency(\.galleryStatsRepository) var galleryStatsRepository
    @Dependency(\.speciesRepository)      var speciesRepository
    @Dependency(\.sharingService)         var sharingService

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                state.isLoading = true
                // The catalog is a bundled in-memory read, so it lands
                // synchronously and the grid draws its slots on the first frame
                // even while the roster is still resolving.
                state.catalog = speciesRepository.allSpecies()
                return .run { [galleryRepository, galleryStatsRepository] send in
                    async let records = galleryRepository.records()
                    async let stats = galleryStatsRepository.loadStats()
                    await send(.loadResolved(
                        records: records,
                        stats: stats
                    ))
                }

            case let .loadResolved(records, stats):
                state.records = records
                state.stats = stats
                state.isLoading = false
                return .none

            case let .speciesTapped(species):
                switch state.route(for: species) {
                case .lockedBiome:
                    return .send(.delegate(.requestPaywall(.galleryLockedBiome)))
                case .cappedCreature:
                    return .send(.delegate(.requestPaywall(.galleryFreeCap)))
                case .preview:
                    return .send(.delegate(.openSpeciesPreview(species)))
                case let .entry(record):
                    // One creature needs no list to choose from - a roster of
                    // one is a screen that exists only to be tapped through.
                    return .send(.delegate(.openEntry(record)))
                case .roster:
                    return .send(.delegate(.openSpeciesRoster(species)))
                }

            case .capBannerTapped:
                return .send(.delegate(.requestPaywall(.galleryFreeCap)))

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
            case .onLoad:
                // Fires against pre-base state, so the counts are whatever the
                // previous load left behind (zero on a cold open). That is the
                // established shape for this screen's view event.
                return [
                    .screen(.gallery),
                    .track(.init(
                        id: .galleryViewed,
                        properties: [
                            .recordsCount:     .int(state.sortedRecords.count),
                            .speciesCollected: .int(state.collection.speciesCollected),
                            .freeCapApplies:   .bool(state.freeCapApplies),
                            .isPremium:        .bool(state.entitlement.isPremium),
                        ]
                    )),
                ]

            case let .speciesTapped(species):
                switch state.route(for: species) {
                case .lockedBiome:
                    return [.track(.init(
                        id: .galleryLockedBiomeTapped,
                        properties: [
                            .theme:     .string(species.theme.analyticsName),
                            .speciesId: .string(species.id),
                        ]
                    ))]
                case .cappedCreature:
                    // The free cap, reported as the free cap - the same event a
                    // capped row inside a roster fires.
                    return [.track(.init(id: .galleryFreeCapOverlayTapped))]
                case .preview, .entry, .roster:
                    break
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
