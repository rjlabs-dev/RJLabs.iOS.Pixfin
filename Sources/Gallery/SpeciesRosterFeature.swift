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
/// Reached from **every collected species cell**, a raising of one included:
/// the grid is predictable only if identical-looking cells land on the same kind
/// of screen, and a list of one still carries the header's "Raised 1 time" and
/// the free cap's lock veil - which is drawn on a row, and nowhere else.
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
        ///
        /// It is a **snapshot**, taken when this screen was pushed, which is why
        /// `isLocked` reads the entitlement below rather than this set alone.
        public let lockedRecordIDs: Set<UUID>

        /// App-wide premium entitlement, read live off the same slice every
        /// other premium surface reads.
        ///
        /// **This screen used to gate on the snapshot alone, and a purchase made
        /// from it did not release the rows that prompted it.** A locked row
        /// opens the paywall, the paywall publishes the new entitlement to this
        /// slice, the grid underneath unlocks in place - and the roster the user
        /// was actually looking at stayed veiled, because its set was captured
        /// on push and nothing was pushing a new one down.
        ///
        /// Reading the entitlement here is not re-deriving the cap. The cap
        /// itself still belongs to the list; what this applies is the premium
        /// short-circuit the list's own computation starts with, and that is a
        /// rule this screen can see in full. Doing it here rather than fanning a
        /// fresh set down from the stack on `.subscribed` also covers every
        /// other way premium can arrive while this screen is up - a restore from
        /// Settings, a launch reconcile, a renewal landing - none of which pass
        /// through that one delegate.
        @Shared(.iapEntitlements) var entitlement: Entitlement

        /// Journeys resolved by id, for the row captions.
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
            guard !entitlement.isPremium else { return false }
            return lockedRecordIDs.contains(record.id)
        }

        func journey(for record: GalleryRecord) -> Journey? {
            journeysByID[record.journeyID]
        }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(species)
            hasher.combine(records)
            hasher.combine(lockedRecordIDs)
            hasher.combine(journeysByID)
            hasher.combine(entitlement)
        }
    }

    public enum Action: Sendable {
        case onLoad

        /// The screen this destination was revealed to again, by a pop above it or a sheet
        /// closing over it, so it re-reports what is on it.
        ///
        /// The hosting stack owns the `$screen` - it is the only thing that can see what a
        /// pop revealed - but not the payload, so the view event comes from here. Without
        /// it the two stop counting the same thing for a pushed destination.
        case screenReappeared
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

    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .gallerySpeciesRosterViewed,
            properties: [
                .speciesId:   .string(state.species.id),
                .theme:       .string(state.species.theme.analyticsName),
                .raisedCount: .int(state.records.count),
            ]
        ))
    }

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

            case .screenReappeared:
                return .none

            case let .recordTapped(record):
                // A locked row renders its own veil and routes through
                // `lockedRowTapped`, but the guard is repeated here so a
                // VoiceOver activation or a stale view can't slip past it.
                guard !state.isLocked(record) else {
                    return .send(.delegate(.requestPaywall(.galleryFreeCapRow)))
                }
                return .send(.delegate(.openEntry(record)))

            // The row veil, not the grid's banner: same cap, different surface,
            // and its own entry point so the funnel can tell them apart. A tap
            // here is a specific creature the user named being withheld, which is
            // a different ask from the banner's arithmetic.
            case .lockedRowTapped:
                return .send(.delegate(.requestPaywall(.galleryFreeCapRow)))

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
                return [.screen(.gallerySpeciesRoster), Self.viewedCommand(state: state)]

            // The track without the screen: the stack announces that itself, having worked
            // out which destination the pop or the dismissal revealed.
            case .screenReappeared:
                return [Self.viewedCommand(state: state)]

            case let .recordTapped(record):
                guard !state.isLocked(record) else { return [] }
                // Journey rides along because every row here is the same
                // species, so the scene is one of the few things that separates
                // two of them. An event about which row was tapped that can't
                // name the journey can't say which scene people go back to.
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
        // No variant: this header stands for the SPECIES, above a list whose
        // rows may be several raisings of it with different colour morphs. The
        // morph belongs to a row, not to the header over all of them.
        CreatureHeroArt(species: species, stage: species.growthStages.last, metrics: .rosterHeader)
    }
}
