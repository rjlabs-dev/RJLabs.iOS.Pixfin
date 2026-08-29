import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Paywall
import SharedUI
import SwiftUI

/// Every creature the user has raised of one species.
///
/// Reached when a species cell has **two or more** records, or exactly one that
/// has aged out past the free cap - this screen draws that creature's lock veil,
/// and is the only place it is drawn. A single *unlocked* creature skips straight
/// to its entry, because a list of one exists only to be tapped through.
///
/// The design problem this screen solves: every creature here is the same
/// species, so the sprite, the scientific name and the growth ladder are
/// identical down the list. Repeating them per row would be a column of
/// duplicates. So the shared identity is stated **once**, in the header, and
/// the rows carry only what actually differs between two raisings of the same
/// animal - the name the user gave it, the journey it swam, how long it took,
/// and when it finished.
@Reducer
public struct SpeciesRosterFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        public let species: Species
        /// Newest-matured first, as everywhere else records are listed.
        public let records: [GalleryRecord]
        /// The records a free user has aged out of past the 3-creature cap.
        /// Computed once by the gallery list (which is the only place that
        /// knows the whole roster's ordering) and handed down, so this screen
        /// never re-derives a rule it can only see part of.
        public let lockedRecordIDs: Set<UUID>

        /// Journeys resolved by id, for the row captions and spine tints.
        /// Populated synchronously on `.onLoad`; a journey id that no longer
        /// resolves simply drops its caption rather than blocking the row.
        var journeysByID: [String: Journey] = [:]

        public init(
            species: Species,
            records: [GalleryRecord],
            lockedRecordIDs: Set<UUID> = []
        ) {
            self.species = species
            self.records = records
            self.lockedRecordIDs = lockedRecordIDs
        }

        func isLocked(_ record: GalleryRecord) -> Bool {
            lockedRecordIDs.contains(record.id)
        }

        func journey(for record: GalleryRecord) -> Journey? {
            journeysByID[record.journeyID]
        }
    }

    public enum Action: Sendable {
        case onLoad
        case recordTapped(GalleryRecord)
        case lockedRowTapped
        case shareTapped(GalleryRecord)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case openEntry(GalleryRecord)
        case requestPaywall(PaywallEntryPoint)
    }

    @Dependency(\.journeyRepository) var journeyRepository
    @Dependency(\.sharingService)    var sharingService

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad:
                // Bundled in-memory lookups, so no effect is warranted - the
                // captions are there on the first frame.
                var resolved: [String: Journey] = [:]
                for record in state.records where resolved[record.journeyID] == nil {
                    if let journey = journeyRepository.journey(id: record.journeyID) {
                        resolved[record.journeyID] = journey
                    }
                }
                state.journeysByID = resolved
                return .none

            case let .recordTapped(record):
                // A locked row renders its own veil and routes through
                // `lockedRowTapped`, but the guard is repeated here so a
                // VoiceOver activation or a stale view can't slip past it.
                guard !state.isLocked(record) else {
                    return .send(.delegate(.requestPaywall(.galleryFreeCap)))
                }
                return .send(.delegate(.openEntry(record)))

            case .lockedRowTapped:
                return .send(.delegate(.requestPaywall(.galleryFreeCap)))

            case let .shareTapped(record):
                // Share the matured creature - the roster shows the terminal
                // sprite, and this screen has no stage scrubber.
                let scene = journeyRepository.scene(
                    journeyID: record.journeyID,
                    theme: record.theme,
                    progress: 1
                )
                return .run { [sharingService, scene] _ in
                    let matureIndex = max(0, record.species.growthStages.count - 1)
                    await sharingService.share(
                        .creaturePortrait(record, stageIndex: matureIndex, scene: scene)
                    )
                }

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.gallerySpeciesRoster),
                    .track(.init(
                        id: .gallerySpeciesRosterViewed,
                        properties: [
                            .speciesId:   .string(state.species.id),
                            .theme:       .string(state.species.theme.analyticsName),
                            .raisedCount: .int(state.records.count),
                        ]
                    )),
                ]

            case let .recordTapped(record):
                guard !state.isLocked(record) else { return [] }
                // Journey rides along because on this screen it is the whole
                // visual axis: every row is the same species, so the journey's
                // palette spine is the one thing that tells two rows apart. An
                // event about which row was tapped that can't name the journey
                // can't say which scene people go back to.
                return [.track(.init(
                    id: .galleryRecordTapped,
                    properties: [
                        .tankId:         .string(record.tankID.uuidString),
                        .speciesId:      .string(record.species.id),
                        .theme:          .string(record.theme.analyticsName),
                        .tankOrdinal:    .int(record.tankOrdinal),
                        .journeyId:      .string(record.journeyID),
                        .daysToComplete: .int(record.daysToComplete),
                    ]
                ))]

            case .lockedRowTapped:
                return [.track(.init(id: .galleryFreeCapOverlayTapped))]

            // Same event id and same payload shape as the entry screen's Share,
            // so the two surfaces aggregate as one share number.
            case let .shareTapped(record):
                return [.track(.init(
                    id: .galleryShareTapped,
                    properties: [
                        .tankId:      .string(record.tankID.uuidString),
                        .speciesId:   .string(record.species.id),
                        .theme:       .string(record.theme.analyticsName),
                        .tankOrdinal: .int(record.tankOrdinal),
                        .journeyId:   .string(record.journeyID),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct SpeciesRosterView: View {

    let store: StoreOf<SpeciesRosterFeature>

    public init(store: StoreOf<SpeciesRosterFeature>) {
        self.store = store
    }

    public var body: some View {
        // Pushed onto the Gallery's stack, so no `NavigationStack` of its own
        // (nesting two trips `AnyNavigationPath.Error.comparisonTypeMismatch`)
        // and no close button - the system back chevron is the dismissal
        // affordance.
        ScrollView(.vertical) {
            SpeciesRosterContent(store: store)
                .containerRelativeFrame(.horizontal)
        }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.SpeciesRoster.root)
        .navigationTitle(store.species.displayNameText)
        .navigationBarTitleDisplayMode(.inline)
        .onLoad { store.send(.onLoad) }
    }
}

/// Inner content block extracted from `SpeciesRosterView` so snapshot tests can
/// render it via `.image(layout: .sizeThatFits)` without fighting `ScrollView`'s
/// lack of intrinsic height. Marked `internal` so `@testable import Gallery`
/// exposes it to the test target.
struct SpeciesRosterContent: View {

    let store: StoreOf<SpeciesRosterFeature>

    var body: some View {
        VStack(spacing: 24) {
            header

            VStack(spacing: 10) {
                ForEach(store.records) { record in
                    CreatureLogRow(
                        record: record,
                        journey: store.state.journey(for: record),
                        isLocked: store.state.isLocked(record),
                        onTap: { store.send(.recordTapped(record)) },
                        onLockedTap: { store.send(.lockedRowTapped) },
                        onShare: { store.send(.shareTapped(record)) }
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    /// The identity every row would otherwise repeat: the species' matured
    /// sprite over its biome gradient, its two names, and how many of it the
    /// user has raised.
    private var header: some View {
        let species = store.species

        return VStack(spacing: 16) {
            ZStack {
                ThemeBackdrop(species.theme)
                creatureArt(for: species)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .frame(height: CreatureHeroArt.Metrics.rosterHeader.bandHeight)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            VStack(spacing: 4) {
                species.displayNameText
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: species.scientificName)
                    .font(.body.italic())
                    .foregroundStyle(.secondary)
                Text("Gallery.Roster.RaisedCount \(store.records.count)", bundle: .module)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            // Name, scientific name and count read as one identity phrase.
            .accessibilityElement(children: .combine)
        }
    }

    /// The species' matured sprite.
    ///
    /// `CreatureHeroArt` carries the width cap that keeps a long thin creature
    /// centred at its own resolution instead of stretched across the header, and
    /// the SF Symbol fallback for an imageset that hasn't shipped.
    private func creatureArt(for species: Species) -> some View {
        CreatureHeroArt(species: species, stage: species.growthStages.last, metrics: .rosterHeader)
    }
}
