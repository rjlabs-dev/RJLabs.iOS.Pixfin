#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Gallery

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryEntrySnapshotTests {

    /// Octavia / octopus — exercises the non-fish symbol path
    /// (`circle.hexagongrid.fill`) and the tropicalReef gradient. The seed
    /// record carries a per-day series, so this also covers the per-tank
    /// breakdown (peak callouts + the steps/water bar rows).
    private static let record = MockGalleryRepository.seedRecord(speciesID: "octopus")

    /// A record with no per-day series, covering the breakdown-hidden layout
    /// (a pre-patch read or a rare archival-query failure).
    private static let recordWithoutBreakdown: GalleryRecord = {
        var record = MockGalleryRepository.seedRecord(speciesID: "jellyfish")
        record.dailyEffort = []
        return record
    }()

    @Test(arguments: SnapshotLanguage.allCases)
    func snapshot(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                // Pin the stage scrubber to the mature (terminal) index so the
                // snapshot mirrors the live feature's first-paint default
                // (`State.init(record:)` lands on the same index).
                let matureIndex = max(0, Self.record.species.growthStages.count - 1)
                let view = GalleryEntryContent(
                    record: Self.record,
                    stageIndex: .constant(matureIndex)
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
                    named: "octavia-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    @Test(arguments: SnapshotLanguage.allCases)
    func withoutBreakdownSnapshot(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let record = Self.recordWithoutBreakdown
                let matureIndex = max(0, record.species.growthStages.count - 1)
                let view = GalleryEntryContent(
                    record: record,
                    stageIndex: .constant(matureIndex)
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
                    named: "no-breakdown-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }
}
#endif
