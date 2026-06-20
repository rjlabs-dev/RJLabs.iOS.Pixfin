#if os(iOS)
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import SharedUI

/// Snapshot coverage for the two share artifacts `SharingService` renders to
/// images: `CreaturePortraitCard` and `StatsSummaryCard`. Both are fixed-size
/// (360×450) so there's no device axis — only light/dark, captured via the
/// `.sizeThatFits` strategy directly on the SwiftUI view (the card's own
/// `.frame` gives it an intrinsic size, so no `UIHostingController` is needed).
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct ShareCardSnapshotTests {

    @Test(arguments: ShareCardFixtures.Portrait.allCases, ShareCardFixtures.Appearance.allCases)
    func creaturePortrait(fixture: ShareCardFixtures.Portrait, appearance: ShareCardFixtures.Appearance) {
        let view = CreaturePortraitCard(record: fixture.record, stageIndex: fixture.stageIndex)
            .environment(\.colorScheme, appearance.colorScheme)
            .preferredColorScheme(appearance.colorScheme)

        assertSnapshot(
            of: view,
            as: .image(
                precision: 0.99,
                perceptualPrecision: 0.98,
                layout: .sizeThatFits,
                traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
            ),
            named: "\(fixture.label)-\(appearance.label)"
        )
    }

    @Test(arguments: ShareCardFixtures.Stats.allCases, ShareCardFixtures.Appearance.allCases)
    func statsSummary(fixture: ShareCardFixtures.Stats, appearance: ShareCardFixtures.Appearance) {
        let view = StatsSummaryCard(data: fixture.data)
            .environment(\.colorScheme, appearance.colorScheme)
            .preferredColorScheme(appearance.colorScheme)

        assertSnapshot(
            of: view,
            as: .image(
                precision: 0.99,
                perceptualPrecision: 0.98,
                layout: .sizeThatFits,
                traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
            ),
            named: "\(fixture.label)-\(appearance.label)"
        )
    }
}

// MARK: - Fixtures (non-isolated; pure value construction)

/// Fixed test inputs for the share-card snapshots. Kept out of the
/// `@MainActor` suite so the value-building stays non-isolated, and species
/// are defined inline (rather than reusing the atlas test's `@MainActor`
/// list) with real ids + growth-stage ids so the sprites resolve against
/// `SharedUI`'s `Bundle.module` instead of the SF Symbol fallback.
enum ShareCardFixtures {

    enum Appearance: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum Portrait: String, CaseIterable, Sendable {
        case goldfishMature      // freshwater, terminal stage
        case octopusAdult        // tropical reef, terminal (semelparous → "adult")
        case gulperEelAdult      // deep sea, terminal
        case goldfishJuvenile    // a non-terminal stage, to lock the stage-index render

        var label: String { rawValue }

        var species: Species {
            switch self {
            case .goldfishMature, .goldfishJuvenile: return .goldfish
            case .octopusAdult:                      return .octopus
            case .gulperEelAdult:                    return .gulperEel
            }
        }

        var stageIndex: Int {
            switch self {
            case .goldfishMature, .octopusAdult, .gulperEelAdult:
                return species.growthStages.count - 1
            case .goldfishJuvenile:
                return 2 // juvenile in the 5-stage goldfish ladder
            }
        }

        var record: GalleryRecord {
            switch self {
            case .goldfishMature:
                return ShareCardFixtures.record(species, name: "Goldie",  days: 5,  steps: 52_000,  water: 15)
            case .goldfishJuvenile:
                return ShareCardFixtures.record(species, name: "Goldie",  days: 5,  steps: 31_000,  water: 8)
            case .octopusAdult:
                return ShareCardFixtures.record(species, name: "Octavia", days: 11, steps: 118_500, water: 30)
            case .gulperEelAdult:
                return ShareCardFixtures.record(species, name: "Gulper",  days: 9,  steps: 102_700, water: 30)
            }
        }
    }

    enum Stats: String, CaseIterable, Sendable {
        case activeWeek   // every day populated
        case sparseWeek   // mostly-zero week — exercises the dimmed-bar path
        case premiumWeek  // active week + the subscriber all-time records section

        var label: String { rawValue }

        var data: StatsShareData {
            switch self {
            case .activeWeek:
                return ShareCardFixtures.statsData(
                    stepCounts:  [4_200, 8_100, 6_500, 9_800, 7_300, 11_200, 5_400],
                    waterCounts: [2, 3, 2, 4, 1, 3, 2]
                )
            case .sparseWeek:
                return ShareCardFixtures.statsData(
                    stepCounts:  [0, 5_600, 0, 0, 3_100, 0, 0],
                    waterCounts: [0, 1, 0, 0, 2, 0, 0]
                )
            case .premiumWeek:
                return ShareCardFixtures.statsData(
                    stepCounts:  [4_200, 8_100, 6_500, 9_800, 7_300, 11_200, 5_400],
                    waterCounts: [2, 3, 2, 4, 1, 3, 2],
                    records: [
                        ShareStatRecord(label: "Best day", value: "18,432 steps"),
                        ShareStatRecord(label: "Fastest tank", value: "4 days"),
                        ShareStatRecord(label: "Most-raised", value: "Giant Squid"),
                    ]
                )
            }
        }
    }

    // MARK: Builders

    /// Fixed anchor (2026-05-01 00:00 UTC) so date-derived output is stable.
    static let anchor = Date(timeIntervalSince1970: 1_778_025_600)

    static func record(_ species: Species, name: String, days: Int, steps: Int, water: Int) -> GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "FECA0000-0000-0000-0000-000000000001")!,
            tankID: UUID(uuidString: "FECA0000-0000-0000-0000-0000000000A1")!,
            tankOrdinal: 1,
            creatureName: name,
            species: species,
            theme: species.theme,
            startedAt: anchor,
            completedAt: anchor,
            daysToComplete: days,
            totalSteps: steps,
            totalWaterLogs: water,
            seed: 0
        )
    }

    static func statsData(
        stepCounts: [Int],
        waterCounts: [Int],
        records: [ShareStatRecord] = []
    ) -> StatsShareData {
        func series(_ counts: [Int]) -> [DayCount] {
            counts.enumerated().map {
                DayCount(day: DayKey(year: 2026, month: 5, day: $0.offset + 1), count: $0.element)
            }
        }
        return StatsShareData(
            steps: series(stepCounts),
            water: series(waterCounts),
            windowStart: anchor,
            windowEnd: anchor.addingTimeInterval(7 * 86_400),
            records: records
        )
    }
}

// MARK: - Inline species (real ids + stage ids so sprites resolve)

private extension Species {

    static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Octopus vulgaris",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "circle.hexagongrid.fill"
    )

    static let gulperEel = Species(
        id: "gulper-eel",
        theme: .deepSea,
        scientificName: "Eurypharynx pelecanoides",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "leptocephalus", nameKey: "GrowthStage.Leptocephalus"),
            GrowthStage(id: "juvenile",      nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",         nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "fish.fill"
    )
}
#endif
