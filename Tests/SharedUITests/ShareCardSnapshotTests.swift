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

/// Snapshot coverage for the share artifacts `SharingService` renders to images:
/// `TankProgressCard`, `CreaturePortraitCard`, `CreatureRosterCard`,
/// `ProgressSummaryCard` and `MemoryShareCard`. Each card carries its own `.frame`, so there's no device
/// axis — only light/dark and the feed/story aspect, captured via the
/// `.sizeThatFits` strategy directly on the SwiftUI view (the card's own `.frame`
/// gives it an intrinsic size, so no `UIHostingController` is needed).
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

    /// The Progress tab's card, with and without the two lines a reader's post can leave out - the
    /// rise since the plan started, and the creature - and with neither, on a plan's first day; and a
    /// plan that started past 8,000 a day, whose bar is the tab's scale of today's goal against the
    /// target.
    @Test(arguments: ShareCardFixtures.ProgressSummary.allCases, SnapshotLanguage.allCases)
    func progressSummary(fixture: ShareCardFixtures.ProgressSummary, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            for format in ShareCardFormat.allCases {
                let view = ProgressSummaryCard(data: fixture.data, format: format)
                    .environment(\.colorScheme, appearance.colorScheme)
                    .snapshotLanguage(language)
                    .preferredColorScheme(appearance.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                    ),
                    named: "plan-\(fixture.label)-\(format.rawValue)-\(appearance.label)",
                    language: language
                )
            }
        }
    }

    /// A memory's card: a landscape and an upright photo (both cropped to the one frame), a line
    /// at the 60-character cap, a photo with no line, no steps to lead with, and a six-figure day.
    @Test(arguments: ShareCardFixtures.Memory.allCases, SnapshotLanguage.allCases)
    func memory(fixture: ShareCardFixtures.Memory, language: SnapshotLanguage) {
        for appearance in ShareCardFixtures.appearances(for: language) {
            for format in ShareCardFormat.allCases {
                let view = MemoryShareCard(data: fixture.data, format: format)
                    .environment(\.colorScheme, appearance.colorScheme)
                    .snapshotLanguage(language)
                    .preferredColorScheme(appearance.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                    ),
                    named: "memory-\(fixture.label)-\(format.rawValue)-\(appearance.label)",
                    language: language
                )
            }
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
                return ShareCardFixtures.record(species, name: "Goldie",  days: 5,  steps: 52_000)
            case .goldfishJuvenile:
                return ShareCardFixtures.record(species, name: "Goldie",  days: 5,  steps: 31_000)
            case .octopusAdult:
                return ShareCardFixtures.record(species, name: "Octavia", days: 11, steps: 118_500)
            case .gulperEelAdult:
                return ShareCardFixtures.record(species, name: "Gulper",  days: 9,  steps: 102_700)
            }
        }
    }

    /// In-progress tank states worth locking: a fresh tank, a mid-tank report
    /// (the day the card is most likely to be posted), a tank one walk from its
    /// creature's last stage (the most grown a running tank gets - reaching the
    /// last stage completes it), and a report from a tank with no readable step
    /// data, where nothing has grown and the today line is left out — plus two
    /// that vary the *backdrop* rather than the tank (see `scene`).
    enum Progress: String, CaseIterable, Sendable {
        case dayOne
        case midTank
        case nearlyGrown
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
        /// The rest draw `petal-raft` (Satoyama's rose water, clumped petals),
        /// each at its own steps fraction, so they span the journey's keyframes -
        /// its hue deepening from day 1 to a nearly-finished tank - while the
        /// petals stay at the one standard density every card carries. A day-1
        /// card and a nearly-grown one landing different amounts of water would
        /// be the regression.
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
            case .nearlyGrown:
                return Self.petalRaft(progress: 0.84)
            case .noHealthSteps:
                return Self.petalRaft(progress: 0)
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
                    steps: 2_400, todaySteps: 2_400,
                    scene: scene
                )
            case .midTank, .stormBand, .noScene:
                // 16,052 of 40,000 steps is growth segment 1 of 4: a fry.
                return ShareCardFixtures.progress(
                    day: 3, stageIndex: 1,
                    steps: 16_052, todaySteps: 5_888,
                    scene: scene
                )
            case .nearlyGrown:
                // 33,500 of 40,000 steps is growth segment 3 of 4: a sub-adult.
                return ShareCardFixtures.progress(
                    day: 6, stageIndex: 3,
                    steps: 33_500, todaySteps: 4_100,
                    scene: scene
                )
            case .noHealthSteps:
                // Unreadable steps grow nothing, and leave no today line to draw.
                return ShareCardFixtures.progress(
                    day: 3, stageIndex: 0,
                    steps: 0, todaySteps: nil,
                    scene: scene
                )
            }
        }
    }

    /// The Progress tab's card: a plan two weeks along - 6,500 a day, up 1,700 from before it,
    /// seven goals met and a juvenile goldfish in its Shubunkin colours - and the same plan without
    /// the rise, without the creature, and a plan on its first day with neither, nor a goal met.
    /// And a plan that started at 11,100 a day and is at 11,500, seven goals met and the same
    /// goldfish: no bar from its start, which would read as a fall to 8,000, but "Your plan: 11,500"
    /// pointed at past "Target: 8,000" on the tab's scale.
    enum ProgressSummary: String, CaseIterable, Sendable {
        case full
        case withoutRise
        case withoutCompanion
        case firstDay
        case pastTarget

        var label: String { rawValue }

        var data: ProgressShareData {
            switch self {
            case .full:
                return ProgressShareData(
                    goal: 6_500,
                    rise: 1_700,
                    bar: ShareCardFixtures.twoWeekBar,
                    goalsMet: ShareCardFixtures.goalsMet,
                    companion: ShareCardFixtures.companion
                )
            case .withoutRise:
                return ProgressShareData(
                    goal: 6_500,
                    bar: ShareCardFixtures.twoWeekBar,
                    goalsMet: ShareCardFixtures.goalsMet,
                    companion: ShareCardFixtures.companion
                )
            case .withoutCompanion:
                return ProgressShareData(
                    goal: 6_500,
                    rise: 1_700,
                    bar: ShareCardFixtures.twoWeekBar,
                    goalsMet: ShareCardFixtures.goalsMet
                )
            case .firstDay:
                return ProgressShareData(
                    goal: 4_800,
                    bar: .fromStart(start: 4_800, target: 8_000, fraction: 0)
                )
            case .pastTarget:
                return ProgressShareData(
                    goal: 11_500,
                    bar: .againstTarget(goal: 11_500, target: 8_000),
                    goalsMet: ShareCardFixtures.goalsMet,
                    companion: ShareCardFixtures.companion
                )
            }
        }
    }

    /// A plan that started at 4,800 and is at 6,500 today: 1,700 of the 3,200 to 8,000.
    static let twoWeekBar = ProgressShareData.Bar.fromStart(start: 4_800, target: 8_000, fraction: 0.53125)

    /// Seven goals met, and a week from Monday 18 May 2026: Monday met, Tuesday 60% of the way,
    /// Wednesday met, Thursday - today - 45% so far, and three days to come. Laid out in this order
    /// whatever the recording machine's first weekday, since the order is the tab's to pass.
    static let goalsMet = ProgressShareData.GoalsMet(
        count: 7,
        week: [
            .init(day: DayKey(year: 2026, month: 5, day: 18), fraction: 1, isMet: true, isToday: false),
            .init(day: DayKey(year: 2026, month: 5, day: 19), fraction: 0.6, isMet: false, isToday: false),
            .init(day: DayKey(year: 2026, month: 5, day: 20), fraction: 1, isMet: true, isToday: false),
            .init(day: DayKey(year: 2026, month: 5, day: 21), fraction: 0.45, isMet: false, isToday: true),
            .init(day: DayKey(year: 2026, month: 5, day: 22), fraction: 0, isMet: false, isToday: false),
            .init(day: DayKey(year: 2026, month: 5, day: 23), fraction: 0, isMet: false, isToday: false),
            .init(day: DayKey(year: 2026, month: 5, day: 24), fraction: 0, isMet: false, isToday: false),
        ]
    )

    /// A juvenile goldfish in its Shubunkin colours, named by the reader.
    static let companion = ProgressShareData.Companion(
        name: "Goldie",
        species: .goldfish,
        stageIndex: 2,
        variantID: "shubunkin"
    )

    enum Memory: String, CaseIterable, Sendable {
        case landscape   // a photo held sideways, with a line
        case upright     // a photo held upright, with a line
        case longLine    // a line at the 60-character cap
        case noLine      // a photo without a line
        case noSteps     // Health had no steps to give: no headline, never a zero
        case manySteps   // a six-figure day, the headline's longest

        var label: String { rawValue }

        var data: MemoryShareData {
            let photo: Data
            switch self {
            case .upright: photo = ShareCardFixtures.photo(width: 450, height: 600)
            default:       photo = ShareCardFixtures.photo(width: 600, height: 450)
            }
            let caption: String?
            switch self {
            case .longLine: caption = "Rain all morning, then the long way home by the river paths!"
            case .noLine:   caption = nil
            default:        caption = "Walked to the park after work"
            }
            let steps: Int?
            switch self {
            case .noSteps:   steps = nil
            case .manySteps: steps = 104_250
            default:         steps = 8_412
            }
            return MemoryShareData(
                photo: photo,
                caption: caption,
                // Midday, so the date reads the same in any time zone the suite runs in.
                date: ShareCardFixtures.anchor.addingTimeInterval(12 * 3_600),
                steps: steps,
                theme: .freshwater,
                scene: JourneyScene(
                    journey: BundledJourneyRepository().journey(
                        id: BundledJourneyRepository.JourneyID.petalRaft
                    )!,
                    progress: 0.5
                )
            )
        }
    }

    /// A stand-in photo, drawn the same every run: a sky over a park's grass, with a sun, so a
    /// crop that loses the frame's edges shows.
    static func photo(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor(red: 0.53, green: 0.78, blue: 0.95, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height * 0.6))
            UIColor(red: 0.36, green: 0.62, blue: 0.29, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: height * 0.6, width: width, height: height * 0.4))
            UIColor(red: 1, green: 0.85, blue: 0.35, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: width * 0.7, y: height * 0.12, width: width * 0.14, height: width * 0.14))
        }.pngData()!
    }

    // MARK: Builders

    /// Fixed anchor (2026-05-01 00:00 UTC) so date-derived output is stable.
    static let anchor = Date(timeIntervalSince1970: 1_778_025_600)

    static func record(_ species: Species, name: String, days: Int, steps: Int) -> GalleryRecord {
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

    /// Tank #1's 40,000-step budget over the 5-stage goldfish's growth
    /// segments — the shape the Home tab renders for a first tank.
    static func progress(
        day: Int,
        stageIndex: Int,
        steps: Int,
        todaySteps: Int?,
        scene: JourneyScene? = nil
    ) -> TankProgressShareData {
        TankProgressShareData(
            creatureName: "Goldie",
            species: .goldfish,
            theme: .freshwater,
            stageIndex: stageIndex,
            dayNumber: day,
            stepDelta: steps,
            stepBudget: 40_000,
            // 5-stage goldfish → 4 growth segments, one per stage transition.
            segmentsPerBar: 4,
            todaySteps: todaySteps,
            scene: scene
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
