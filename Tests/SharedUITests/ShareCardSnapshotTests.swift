#if os(iOS)
import AppDependencies
import AppTesting
import Foundation
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import SharedUI

/// Snapshot coverage for the three share artifacts `SharingService` renders to
/// images: `TankProgressCard`, `CreaturePortraitCard`, and `StatsSummaryCard`.
/// Each card carries its own `.frame`, so there's no device axis — only
/// light/dark and (for the two creature cards) the feed/story aspect, captured
/// via the `.sizeThatFits` strategy directly on the SwiftUI view (the card's own
/// `.frame` gives it an intrinsic size, so no `UIHostingController` is needed).
///
/// The aspect axis is an inner loop rather than a third `arguments:` collection
/// — Swift Testing's parameterized overload tops out at two — with the format
/// folded into `named:` so each combination still gets its own reference image.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct ShareCardSnapshotTests {

    @Test(arguments: ShareCardFixtures.Portrait.allCases, SnapshotLanguage.allCases)
    func creaturePortrait(fixture: ShareCardFixtures.Portrait, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            for format in ShareCardFormat.allCases {
                let view = CreaturePortraitCard(
                    record: fixture.record,
                    stageIndex: fixture.stageIndex,
                    scene: fixture.scene,
                    format: format
                )
                .environment(\.colorScheme, appearance.colorScheme)
                .snapshotLanguage(language)
                .preferredColorScheme(appearance.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                    ),
                    named: "\(fixture.label)-\(format.rawValue)-\(appearance.label)",
                    language: language
                )
            }
        }
    }

    @Test(arguments: ShareCardFixtures.Progress.allCases, SnapshotLanguage.allCases)
    func tankProgress(fixture: ShareCardFixtures.Progress, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            for format in ShareCardFormat.allCases {
                let view = TankProgressCard(data: fixture.data, format: format)
                    .environment(\.colorScheme, appearance.colorScheme)
                    .snapshotLanguage(language)
                    .preferredColorScheme(appearance.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                    ),
                    named: "\(fixture.label)-\(format.rawValue)-\(appearance.label)",
                    language: language
                )
            }
        }
    }

    /// The roster card pins itself to the dark colour-scheme variants (its
    /// labels are all white over a luminance-following gradient), so both
    /// appearance cases should render identically — the axis is kept precisely
    /// to catch a regression that lets the device appearance leak back in.
    ///
    /// The size axis is the substantive one: the grid picks its own density, so
    /// each tier is a different layout (columns, sprite size, whether names
    /// show) and needs its own baseline. `free` is the 3-creature cap, and
    /// `overflowing` is past what the densest grid holds — there the card shows
    /// what fits while the headline keeps stating the true lifetime total.
    @Test(arguments: ShareCardFixtures.RosterSize.allCases, SnapshotLanguage.allCases)
    func creatureRoster(size: ShareCardFixtures.RosterSize, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            for format in ShareCardFormat.allCases {
                let view = CreatureRosterCard(
                    creatures: ShareCardFixtures.roster(count: size.count),
                    total: size.count,
                    format: format
                )
                .environment(\.colorScheme, appearance.colorScheme)
                .snapshotLanguage(language)
                .preferredColorScheme(appearance.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                    ),
                    named: "roster-\(size.label)-\(format.rawValue)-\(appearance.label)",
                    language: language
                )
            }
        }
    }

    @Test(arguments: ShareCardFixtures.Stats.allCases, SnapshotLanguage.allCases)
    func statsSummary(fixture: ShareCardFixtures.Stats, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            let view = StatsSummaryCard(data: fixture.data)
                .environment(\.colorScheme, appearance.colorScheme)
                .snapshotLanguage(language)
                .preferredColorScheme(appearance.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                ),
                named: "\(fixture.label)-\(appearance.label)",
                language: language
            )
        }
    }
}

// MARK: - Fixtures (non-isolated; pure value construction)

/// Fixed test inputs for the share-card snapshots. Kept out of the
/// `@MainActor` suite so the value-building stays non-isolated, and species
/// are defined inline (rather than reusing the atlas test's `@MainActor`
/// list) with real ids + growth-stage ids so the sprites resolve against
/// `SharedUI`'s `Bundle.module` instead of the SF Symbol fallback.
enum ShareCardFixtures {

    /// Appearances to capture for a language — the `Appearance` mirror of
    /// `SnapshotLanguage.themes`: English carries light + dark, every other
    /// language renders light only, since a language baseline tests text fit
    /// and fit doesn't depend on colour scheme.
    static func appearances(for language: SnapshotLanguage) -> [Appearance] {
        language == .en ? Appearance.allCases : [.light]
    }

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

        /// The water each portrait is drawn on. Chosen to spread the backdrop's
        /// three moving parts across the four baselines rather than to match a
        /// species to its likeliest journey: `freshwater-drift` is the theme
        /// gradient with the shared dot, `quiet-pond` a shaped particle on the
        /// same gradient, `moonlit-reef` the only one here with **light rays**
        /// (and a dedicated palette), and `marine-snow` a dedicated palette with
        /// the catalog's one irregular silhouette. Between them a regression in
        /// the gradient, the rays or the particle field fails at least one.
        var scene: JourneyScene {
            let id: String
            switch self {
            case .goldfishMature:   id = BundledJourneyRepository.JourneyID.freshwaterDrift
            case .goldfishJuvenile: id = BundledJourneyRepository.JourneyID.quietPond
            case .octopusAdult:     id = BundledJourneyRepository.JourneyID.moonlitReef
            case .gulperEelAdult:   id = BundledJourneyRepository.JourneyID.marineSnow
            }
            // An archived tank is terminal, so every portrait draws the
            // journey's last keyframe.
            return JourneyScene(
                journey: BundledJourneyRepository().journey(id: id)!,
                progress: 1
            )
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

    /// In-progress tank states worth locking: a fresh tank, a mid-tank report
    /// (the day the card is most likely to be posted), a tank whose creature is
    /// mature but whose steps bar still holds it open (the AND-gate's held-back
    /// state), and a mid-tank report with no readable step data — plus two that
    /// vary the *backdrop* rather than the tank (see `scene`).
    enum Progress: String, CaseIterable, Sendable {
        case dayOne
        case midTank
        case waterFullStepsPending
        case noHealthSteps
        case stormBand
        case noScene

        var label: String { rawValue }

        /// The journey each in-progress card is drawn on.
        ///
        /// Two of these exist for the backdrop rather than for the tank state.
        /// `stormBand` is `river-storm`, the catalog's one `.fallingBand` layer
        /// and so the only case that exercises the rain path — drops, their
        /// wakes, and the froth in the strip — which shares no code with the
        /// ambient field every other journey draws. `noScene` locks the
        /// fallback: a journey id that no longer resolves still has to share, as
        /// the flat theme gradient the cards drew before.
        ///
        /// The rest ramp `petal-raft` (Satoyama's rose water, clumped petals)
        /// across the density curve, so day 1 and a nearly-finished tank land
        /// visibly different amounts of water on the same palette — which is the
        /// coverage ramp doing its job, and the thing a regression would flatten.
        var scene: JourneyScene? {
            switch self {
            case .noScene:
                return nil
            case .stormBand:
                return JourneyScene(
                    journey: BundledJourneyRepository().journey(
                        id: BundledJourneyRepository.JourneyID.riverStorm
                    )!,
                    progress: 0.5
                )
            case .dayOne:
                return Self.petalRaft(progress: 0.06)
            case .midTank:
                return Self.petalRaft(progress: 0.40)
            case .waterFullStepsPending:
                return Self.petalRaft(progress: 0.68)
            case .noHealthSteps:
                return Self.petalRaft(progress: 0.40)
            }
        }

        private static func petalRaft(progress: Double) -> JourneyScene {
            JourneyScene(
                journey: BundledJourneyRepository().journey(
                    id: BundledJourneyRepository.JourneyID.petalRaft
                )!,
                progress: progress
            )
        }

        var data: TankProgressShareData {
            switch self {
            case .dayOne:
                return ShareCardFixtures.progress(
                    day: 1, stageIndex: 0,
                    water: 1, steps: 2_400, todayWater: 1, todaySteps: 2_400,
                    scene: scene
                )
            case .midTank, .stormBand, .noScene:
                return ShareCardFixtures.progress(
                    day: 3, stageIndex: 1,
                    water: 7, steps: 16_052, todayWater: 3, todaySteps: 5_888,
                    scene: scene
                )
            case .waterFullStepsPending:
                return ShareCardFixtures.progress(
                    day: 6, stageIndex: 4,
                    water: 15, steps: 27_300, todayWater: 2, todaySteps: 4_100,
                    scene: scene
                )
            case .noHealthSteps:
                return ShareCardFixtures.progress(
                    day: 3, stageIndex: 1,
                    water: 7, steps: 0, todayWater: 3, todaySteps: nil,
                    scene: scene
                )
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

    /// Roster sizes worth a baseline — one per density tier the card picks
    /// between, plus the free-tier cap and an overflowing collection.
    enum RosterSize: String, CaseIterable, Sendable {
        case free          // the 3-creature free cap
        case small         // 3-column tier, names shown
        case medium        // 4-column tier
        case large         // 5-column tier, names dropped
        case overflowing   // past the densest grid — headline states the true total

        var label: String { rawValue }

        var count: Int {
            switch self {
            case .free:        return 3
            case .small:       return 6
            case .medium:      return 11
            case .large:       return 20
            case .overflowing: return 100
            }
        }
    }

    /// `count` creatures cycling through the three biomes, so any grid density
    /// shows the spread rather than a block of one species.
    static func roster(count: Int) -> [CreatureRosterCard.RosterCreature] {
        let species: [Species] = [.goldfish, .octopus, .gulperEel]
        let names = ["Goldie", "Octavia", "Gulper", "Sunny", "Inky", "Abyss"]
        return (0..<count).map { index in
            .init(
                id: UUID(uuidString: "FECA0000-0000-0000-0000-\(String(format: "%012d", index + 200))")!,
                name: names[index % names.count],
                species: species[index % species.count]
            )
        }
    }

    /// Tank #1 budgets (15 logs / 40,000 steps) with the 5-stage goldfish's
    /// 5-segment water bar and a 5-segment journey — the shape the Home tab
    /// renders for a first tank.
    static func progress(
        day: Int,
        stageIndex: Int,
        water: Int,
        steps: Int,
        todayWater: Int,
        todaySteps: Int?,
        scene: JourneyScene? = nil
    ) -> TankProgressShareData {
        TankProgressShareData(
            creatureName: "Goldie",
            species: .goldfish,
            theme: .freshwater,
            stageIndex: stageIndex,
            dayNumber: day,
            waterLogCount: water,
            waterBudget: 15,
            // 5-stage goldfish → 4 water segments, one per stage transition.
            waterSegmentsPerBar: 4,
            stepDelta: steps,
            stepBudget: 40_000,
            stepsSegmentsPerBar: 5,
            todayWaterLogs: todayWater,
            todaySteps: todaySteps,
            scene: scene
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
