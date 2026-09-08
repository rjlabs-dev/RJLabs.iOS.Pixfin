#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Gallery

/// The logbook screen: one species' header stated once, then a row per raising.
/// The variants exist to pin the thing the layout is for - that rows of the same
/// species stay tellable apart - plus the capped state, which is the only place
/// the free-tier lock now appears.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SpeciesRosterSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.journeyRepository = BundledJourneyRepository()
                    $0.sharingService = InertSharingService()
                } operation: {
                    Store(initialState: variant.state, reducer: { SpeciesRosterFeature() })
                }

                let view = SpeciesRosterContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotGlassDisabled()
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        /// The screen is only reached at two or more, but a one-row render pins
        /// the header's singular copy.
        case single
        /// Three raisings across two journeys - the case the whole layout exists
        /// for, where only the name, the scene and the dates separate the rows.
        case several
        /// A free user past the 3-creature cap: the aged-out row is dimmed and
        /// locked rather than hidden, because it is still a creature they raised.
        case cappedFree

        var state: SpeciesRosterFeature.State {
            let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
            let journeys = BundledJourneyRepository()
            let records: [GalleryRecord]
            var locked: Set<UUID> = []

            switch self {
            case .single:
                records = [Self.record(species: goldfish, index: 0, journeyID: "freshwater-drift")]
            case .several:
                // The middle row wears a colour morph and the other two do not,
                // so one image covers both branches of the row's morph line.
                // Nothing had ever put a variant in front of that branch, which
                // is how it shipped assembling its `LocalizedStringKey` inline
                // and drawing `Morph.shubunkin.Name` on screen instead of the
                // name - invisible to every baseline, because every fixture
                // record was canonical.
                records = [
                    Self.record(species: goldfish, index: 2, journeyID: "quiet-pond"),
                    Self.record(
                        species: goldfish,
                        index: 1,
                        journeyID: "freshwater-drift",
                        variantID: "shubunkin"
                    ),
                    Self.record(species: goldfish, index: 0, journeyID: "quiet-pond"),
                ]
            case .cappedFree:
                records = [
                    Self.record(species: goldfish, index: 2, journeyID: "quiet-pond"),
                    Self.record(species: goldfish, index: 1, journeyID: "freshwater-drift"),
                    Self.record(species: goldfish, index: 0, journeyID: "quiet-pond"),
                ]
                locked = [records[2].id]
            }

            var state = SpeciesRosterFeature.State(
                species: goldfish,
                records: records,
                lockedRecordIDs: locked
            )
            // `.onLoad` resolves these; the fixture seeds them so the captions
            // render without running the reducer.
            state.journeysByID = Dictionary(
                uniqueKeysWithValues: Set(records.map(\.journeyID)).compactMap { id in
                    journeys.journey(id: id).map { (id, $0) }
                }
            )
            return state
        }

        private static func record(
            species: Species,
            index: Int,
            journeyID: String,
            variantID: String? = nil
        ) -> GalleryRecord {
            GalleryRecord(
                id: UUID(uuidString: "AAAA0000-0000-0000-0000-\(String(format: "%012d", index))")!,
                tankID: UUID(uuidString: "AAAA1111-0000-0000-0000-\(String(format: "%012d", index))")!,
                tankOrdinal: index + 1,
                creatureName: ["Goldie", "Sunny", "Bubbles"][index % 3],
                species: species,
                theme: species.theme,
                journeyID: journeyID,
                startedAt: Date(timeIntervalSince1970: TimeInterval(index) * 864_000),
                completedAt: Date(timeIntervalSince1970: TimeInterval(index + 1) * 864_000),
                daysToComplete: 5 + index * 2,
                totalSteps: 40_000,
                totalWaterLogs: 15,
                seed: UInt64(index),
                variantID: variantID
            )
        }

        var label: String { rawValue }
    }
}
#endif
