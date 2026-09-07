#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import CreatureDetail

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct CreatureDetailSnapshotTests {

    /// Fixture: a mid-progress goldfish tank — "Goldie," ~Day 3 worth of
    /// effort, juvenile stage (water segment 2 of 4 for a 5-stage goldfish).
    /// Pulled from the bundled species catalog by id so the sprite resolver
    /// finds a real asset rather than falling through to the SF Symbol.
    private static let tank: Tank = {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        // The snapshot view takes `waterLogsSoFar` directly (see below), so the
        // tank needs no water logs — water lives in the lifetime log now.
        return Tank(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 12_500,
            tankOrdinal: 1,
            companionSpecies: species,
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Goldie"
        )
    }()

    /// Rename-textfield render states. Each variant pins a specific
    /// `draftName` value so the snapshot exercises a distinct visual mode
    /// of the rename affordance — the default-name "looks like a label"
    /// path, the mid-rename "user is typing" path, and the cleared-field
    /// path that reveals the species-id placeholder underneath.
    enum RenameVariant: String, CaseIterable, Sendable {
        /// Field shows the species' chosen name unchanged — the steady
        /// state before the user touches the field.
        case unchanged
        /// Field shows a new name the user has typed but not yet committed.
        case midRename
        /// Field shows nothing — the species-id-lowercase placeholder
        /// ("goldfish") renders in muted color underneath.
        case empty

        var draftName: String {
            switch self {
            case .unchanged: return "Goldie"
            case .midRename: return "Bubbles"
            case .empty:     return ""
            }
        }

        var label: String { rawValue }
    }

    @Test(arguments: RenameVariant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: RenameVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = CreatureDetailContent(
                    tank: Self.tank,
                    stageIndex: 2,
                    draftName: .constant(variant.draftName),
                    stepsSoFar: 26_400,
                    waterLogsSoFar: 6,
                    daysOnTank: 3
                )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "goldfish-\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }
}
#endif
