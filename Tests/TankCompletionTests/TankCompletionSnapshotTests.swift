#if os(iOS)
import AppTesting
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import TankCompletion

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankCompletionSnapshotTests {

    /// Octavia / octopus — exercises the non-fish symbol path
    /// (`circle.hexagongrid.fill`) and the tropicalReef gradient + bloom.
    private static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Enteroctopus dofleini",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "circle.hexagongrid.fill",
        imageAssetName: "octopus"
    )

    private static let record = GalleryRecord(
        id: UUID(uuidString: "DD000000-0000-0000-0000-000000000001")!,
        tankID: UUID(uuidString: "11111111-0000-0000-0000-000000000002")!,
        tankOrdinal: 2,
        creatureName: "Octavia",
        species: octopus,
        theme: .tropicalReef,
        journeyID: "tropical_reef_swim",
        waterSegmentsPerBar: 2,
        stepsSegmentsPerBar: 5,
        startedAt: Date(timeIntervalSinceReferenceDate: 0),
        completedAt: Date(timeIntervalSinceReferenceDate: 86_400 * 8),
        daysToComplete: 8,
        totalSteps: 74_213,
        totalWaterLogs: 23,
        decorPlacements: [],
        seed: 42
    )

    @Test(arguments: Theme.allCases)
    func snapshot(theme: Theme) {
        for device in DeviceConfig.allCases {
            let view = TankCompletionContent(
                record: Self.record,
                onStartNewTapped: {}
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(width: device.width)
            .background(.background)
            .preferredColorScheme(theme.colorScheme)
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "octavia-\(theme.label)-\(device.label)"
            )
        }
    }
}
#endif
