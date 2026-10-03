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
    /// breakdown (peak callout + the steps bar row).
    private static let record = MockGalleryRepository.seedRecord(speciesID: "octopus")

    /// A record with no per-day series, covering the breakdown-hidden layout
    /// (a pre-patch read or a rare archival-query failure).
    ///
    /// Named here rather than taking the dev roster's name for its jellyfish,
    /// so a pet name changed there does not move this baseline: the hero draws
    /// the name, and the layout is what this covers.
    private static let recordWithoutBreakdown: GalleryRecord = {
        let seeded = MockGalleryRepository.seedRecord(speciesID: "jellyfish")
        return GalleryRecord(
            id: seeded.id,
            tankID: seeded.tankID,
            tankOrdinal: seeded.tankOrdinal,
            creatureName: "Bubbles",
            species: seeded.species,
            theme: seeded.theme,
            journeyID: seeded.journeyID,
            growthSegmentsPerBar: seeded.growthSegmentsPerBar,
            stepsSegmentsPerBar: seeded.stepsSegmentsPerBar,
            startedAt: seeded.startedAt,
            completedAt: seeded.completedAt,
            daysToComplete: seeded.daysToComplete,
            totalSteps: seeded.totalSteps,
            decorPlacements: seeded.decorPlacements,
            seed: seeded.seed,
            dailyEffort: [],
            variantID: seeded.variantID
        )
    }()

    @Test(arguments: SnapshotLanguage.allCases)
    func snapshot(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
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
            for device in language.devices(for: theme) {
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

    /// The width cap, which nothing else in this suite reaches.
    ///
    /// Both tests above pin the scrubber to the terminal stage, and terminal
    /// sprites are tall - the octopus is drawn at about a third of the band's
    /// width - so their baselines are byte-identical whether the cap is in place
    /// or deleted. The electric eel is the one archived species whose *terminal*
    /// sprite is a long thin one (1506 x 223 px, 6.8:1), which makes it the only
    /// record that showed a reader this card stretched without their having
    /// scrubbed anywhere, and the only one whose baseline moves.
    ///
    /// One language, because what is under test is geometry and no translation
    /// changes it. `displayScale` is pinned to the scale the device axis is
    /// modelling because the cap is counted in device pixels, so an unpinned one
    /// would compute a different layout on a 3x host than a 2x one. It pins the
    /// cap arithmetic only - the raster scale still comes from the runner, which
    /// is why the other baselines in this suite are 3x images of layouts that
    /// never read it.
    @Test
    func wideTerminalSpriteIsCapped() {
        let record = MockGalleryRepository.seedRecord(speciesID: "electric-eel")
        let matureIndex = max(0, record.species.growthStages.count - 1)
        for theme in Theme.allCases {
            for device in DeviceConfig.allCases {
                let view = GalleryEntryContent(
                    record: record,
                    stageIndex: .constant(matureIndex)
                )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(width: device.width)
                    .background(.background)
                    .environment(\.displayScale, device.displayScale)
                    .snapshotLanguage(.en)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "electric-eel-\(theme.label)-\(device.label)",
                    language: .en
                )
            }
        }
    }
}
#endif
