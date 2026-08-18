import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground

/// Root of the Gallery tab — the matured-creature roster + lifetime stats
/// header + "Browse all species" link.
///
/// Read-only against `galleryRepository` for v1.0: writes happen in Tank's
/// archive flow (it'll mutate `@Shared(.galleryRecords)` directly), never
/// here. State holds the snapshot returned by the repo on `.onLoad` rather
/// than tracking the `@Shared` slice in real time — going through the
/// `galleryRepository` abstraction keeps the feature decoupled from the
/// storage strategy and lets tests inject a fixed roster (e.g.
/// `MockGalleryRepository.seed`) without seeding the App Group container by
/// hand. The free-tier 3-record cap is enforced visually (cells past the
/// cap get a translucent overlay that routes to the paywall) but doesn't
/// filter records out — every matured creature stays in the list, the cap
/// only gates interaction.
@Reducer
public struct GalleryListFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        var records: [GalleryRecord]
        var stats: GalleryStats
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates); the free-tier gallery cap
        /// reads the same slice every other premium surface does.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        var isLoading: Bool

        public init() {
            self.records = []
            self.stats = .zero
            self.isLoading = false
        }

        /// Newest-matured first. Cap-overlay enforcement reads from this
        /// ordering — the *first* three are always interactive; everything
        /// past index 2 gets the lock overlay for non-premium users.
        var sortedRecords: [GalleryRecord] {
            records.sorted { $0.completedAt > $1.completedAt }
        }

        /// Free-tier cap predicate: the user is past 3 archived creatures
        /// AND is not a premium subscriber.
        var freeCapApplies: Bool {
            !entitlement.isPremium && sortedRecords.count > Self.freeCapLimit
        }

        static let freeCapLimit: Int = 3

        /// The creatures the roster share card draws: newest first, and for a
        /// free user only the three the gallery actually shows them. Sharing a
        /// creature the app has locked behind the paywall would put content in
        /// a post that the user can't reach in the app.
        var shareableRoster: [RosterShareCreature] {
            let visible = entitlement.isPremium
                ? sortedRecords
                : Array(sortedRecords.prefix(Self.freeCapLimit))
            return visible.map {
                RosterShareCreature(id: $0.id, name: $0.creatureName, species: $0.species)
            }
        }

        /// True when the cell at `index` (in `sortedRecords`) should render
        /// the locked overlay. Always false for premium users.
        func isLocked(atIndex index: Int) -> Bool {
            !entitlement.isPremium && index >= Self.freeCapLimit
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case loadResolved(records: [GalleryRecord], stats: GalleryStats)
        case recordTapped(GalleryRecord)
        case capOverlayTapped
        case browseSpeciesTapped
        case shareTapped(GalleryRecord)
        /// Share the whole roster as one card (the Gallery toolbar), as
        /// opposed to `shareTapped`'s single-creature portrait.
        case shareRosterTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case openEntry(GalleryRecord)
        case openEncyclopedia
        case requestPaywall
    }

    @Dependency(\.galleryRepository)      var galleryRepository
    @Dependency(\.galleryStatsRepository) var galleryStatsRepository
    @Dependency(\.sharingService)         var sharingService

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                state.isLoading = true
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

            case let .recordTapped(record):
                return .send(.delegate(.openEntry(record)))

            case .capOverlayTapped:
                return .send(.delegate(.requestPaywall))

            case .browseSpeciesTapped:
                return .send(.delegate(.openEncyclopedia))

            case let .shareTapped(record):
                // Share the matured creature (the cell has no stage scrubber,
                // and shows the matured sprite). Fire-and-forget — no
                // follow-up action; analytics is in the `.analytics` modifier.
                return .run { [sharingService] _ in
                    let matureIndex = max(0, record.species.growthStages.count - 1)
                    await sharingService.share(.creaturePortrait(record, stageIndex: matureIndex))
                }

            case .shareRosterTapped:
                // Nothing to show off yet — an empty roster card would just be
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
                return [
                    .screen(.gallery),
                    .track(.init(
                        id: .galleryViewed,
                        properties: [
                            .recordsCount:   .int(state.sortedRecords.count),
                            .freeCapApplies: .bool(state.freeCapApplies),
                            .isPremium:      .bool(state.entitlement.isPremium),
                        ]
                    )),
                ]

            case let .recordTapped(record):
                return [.track(.init(
                    id: .galleryRecordTapped,
                    properties: [
                        .tankId:          .string(record.tankID.uuidString),
                        .speciesId:       .string(record.species.id),
                        .theme:           .string(record.theme.analyticsName),
                        .tankOrdinal:     .int(record.tankOrdinal),
                        .daysToComplete:  .int(record.daysToComplete),
                    ]
                ))]

            case .capOverlayTapped:
                return [.track(.init(id: .galleryFreeCapOverlayTapped))]

            case .browseSpeciesTapped:
                return [.track(.init(id: .galleryBrowseSpeciesTapped))]

            case let .shareTapped(record):
                return [.track(.init(
                    id: .galleryShareTapped,
                    properties: [
                        .tankId:      .string(record.tankID.uuidString),
                        .speciesId:   .string(record.species.id),
                        .theme:       .string(record.theme.analyticsName),
                        .tankOrdinal: .int(record.tankOrdinal),
                    ]
                ))]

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
        // Ambient "Open Water" backdrop behind the whole roster. Mounted on the
        // ScrollView (not the content) so it fills the viewport and stays put
        // while the grid scrolls over it. `sceneOverlayBackdrop(brightInLightMode:)`
        // is applied outermost so both the scrolling content AND the navigation
        // title read the same brightness signal — dark chrome in Light mode over
        // the bright scene, white in Dark mode over the deep scene.
        .background {
            GalleryBackground()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier(AccessibilityID.Gallery.root)
        .navigationTitle(Text("Gallery.Title", bundle: .module))
        // Share the whole roster as one card. Hidden on an empty gallery —
        // "0 creatures raised" is not a post, and an affordance that renders
        // nothing is worse than no affordance.
        .toolbar {
            if !store.sortedRecords.isEmpty {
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

/// The full vertical content stack of the gallery list — extracted from
/// `GalleryListView` so snapshot tests can render it via
/// `.image(layout: .sizeThatFits)` without `ScrollView`'s lack of intrinsic
/// content size getting in the way. Marked `internal` so
/// `@testable import Gallery` exposes it to the test target.
struct GalleryListContent: View {

    @Bindable var store: StoreOf<GalleryListFeature>

    private let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 160), spacing: 12),
    ]

    var body: some View {
        VStack(spacing: 24) {
            GalleryHeaderView(
                stats: store.stats,
                creaturesRaised: store.sortedRecords.count
            )

            if store.sortedRecords.isEmpty {
                GalleryEmptyStateView()
                    .accessibilityIdentifier(AccessibilityID.Gallery.emptyState)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(store.sortedRecords.enumerated()), id: \.element.id) { index, record in
                        GalleryCell(
                            record: record,
                            isLocked: store.state.isLocked(atIndex: index),
                            onTap: { store.send(.recordTapped(record)) },
                            onCapOverlayTap: { store.send(.capOverlayTapped) },
                            onShare: { store.send(.shareTapped(record)) }
                        )
                    }
                }
            }

            BrowseAllSpeciesRow {
                store.send(.browseSpeciesTapped)
            }
            .accessibilityIdentifier(AccessibilityID.Gallery.browseAllSpecies)
        }
    }
}

// MARK: - Background

/// The Gallery tab's ambient "Open Water" backdrop — a theme-neutral ocean-blue
/// water column (calm rising bubbles + a soft downwelling light shaft) that
/// follows system luminance: pale sunlit blue in Light so dark captions read,
/// deep ocean navy in Dark so white captions read.
///
/// Deliberately none of the eight journeys, and distinct from the empty-tank
/// "Still Water" scene. The gallery holds matured creatures from every theme
/// (Freshwater green, Tropical turquoise, Deep-Sea indigo) and each cell already
/// carries its own biome tint, so the backdrop belongs to no single biome — a
/// clean neutral blue lets the theme-tinted cells sit on top without competing,
/// and only breathes through the grid gaps + behind the glass stats pills.
///
/// Store-less and render-only. There is no live "steps" metric here, so a low
/// constant `progress` keeps the drift a gentle ambience rather than a journey
/// current; Reduce Motion drops the current and clamps particle density inside
/// `TankBackgroundView`. Because it observes `accessibilityReduceMotion` in the
/// view and mutates no reducer state, there's no unit/snapshot surface for the
/// motion path — verify it manually with Reduce Motion toggled.
struct GalleryBackground: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Open Water gradient stops (top → bottom), Light + Dark variants in
    /// SharedUI's asset catalog.
    private static let palette: [Color] = (1...4).map {
        Color("Scene.OpenWater.Stop\($0)", bundle: .sharedUI)
    }

    var body: some View {
        TankBackgroundView(
            palette: Self.palette,
            // Calm, slow rising bubbles — the same particle behaviour as the
            // empty-tank "Still Water" scene (low density, slow drift), rather
            // than the busier falling marine-snow.
            // Density rides the unified ramp at this screen's fixed progress; only
            // speed is trimmed, because this is not a tank and a full tank's pace
            // behind static content reads as restless.
            particle: ParticleConfig(kind: .bubbles, speed: 0.2),
            lightRays: .twilight,
            // Gentle drift current — no live "steps" metric here, so a low
            // constant matching the empty tank's.
            progress: 0.45,
            reduceMotion: reduceMotion
        )
    }
}
