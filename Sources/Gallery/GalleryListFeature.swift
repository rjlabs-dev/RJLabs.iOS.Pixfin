import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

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
                        .speciesId:   .string(record.species.id),
                        .theme:       .string(record.theme.analyticsName),
                        .tankOrdinal: .int(record.tankOrdinal),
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
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Gallery.root)
        .navigationTitle(Text("Gallery.Title", bundle: .module))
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
