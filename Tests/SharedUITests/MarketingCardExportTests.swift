#if os(iOS)
import AppDependencies
import Foundation
import Models
import SwiftUI
import Testing
import UIKit

@testable import SharedUI

/// Renders the marketing carousel — day 1 → day 3 → day 5 → day 7 mature →
/// the roster — to PNGs, in both aspects, from fixed seeded states.
///
/// **Why a test and not a UI-test lane.** The screenshot and clip lanes drive
/// XCUITest because their artifacts only exist once the real app is on screen.
/// A share card is the opposite: it is a pure SwiftUI view over a value, and it
/// is never on screen at all — it goes straight from `ImageRenderer` into the
/// share sheet. Driving a simulator to produce it would add a build, a boot, an
/// accessibility-tree wait and a seeded launch to something that is a function
/// call, and would still have no way to capture the image. So the export lives
/// where the card lives.
///
/// **It no-ops unless asked**, and the request arrives as a *file*, not an
/// environment variable. `xcodebuild`'s `TEST_RUNNER_<NAME>` forwarding targets
/// a test runner's host app; an SPM test bundle has no host, so the variable
/// never arrives and the export silently writes nothing. A request file has no
/// such plumbing to get wrong: the `fastlane cards` lane writes
/// `marketing/.card-export` (JSON: output directory, species id, creature
/// name), this test finds it relative to its own source location, exports, and
/// deletes it. Absent the file — every normal ⌘U run — the test returns
/// immediately and writes nothing, the same way fastlane's `snapshot(_:)` is a
/// no-op outside a capture run.
///
/// The states below are authored for the carousel's story, not sampled from a
/// real tank: a first tank (15 logs / 40,000 steps) walked from hatchling to
/// mature so the four frames read as one creature growing up. **Species comes
/// from the bundled catalog**, not a fixture copy, so the exported sprites and
/// stage names are exactly what ships — and every stage index is derived from
/// the water count through the same rule the app uses, so a 3-stage octopus and
/// a 7-stage moray each land on their own correct stages instead of a goldfish's.
@MainActor
@Suite(.serialized)
struct MarketingCardExportTests {

    /// The request file the `cards` lane drops, resolved from this file's own
    /// path (`<root>/Tests/SharedUITests/…` → three levels up). Source-relative
    /// because a test bundle's working directory is the simulator's, not the
    /// repo's.
    static var requestFile: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SharedUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // repo root
            .appending(path: "marketing/.card-export")
    }

    /// What the lane asks for. Only `outputDirectory` is required; omitting
    /// `speciesIDs` exports the entire catalog, which is what a bare
    /// `fastlane cards` does.
    struct Request: Decodable {
        let outputDirectory: String
        /// Nil / absent = every species in the bundled catalog.
        var speciesIDs: [String]?
        /// Only meaningful for a single-species export (the lane rejects it
        /// otherwise) — a catalog-wide run names each creature after its species.
        var creatureName: String?
    }

    @Test("exports the progression carousel per species when the cards lane requests it (no-op otherwise)")
    func exportCarousel() throws {
        let requestURL = Self.requestFile
        guard let json = try? Data(contentsOf: requestURL) else { return }
        // Consume the request so a later plain ⌘U doesn't re-export behind the
        // user's back — even if decoding or rendering below fails.
        defer { try? FileManager.default.removeItem(at: requestURL) }

        let request = try JSONDecoder().decode(Request.self, from: json)
        guard !request.outputDirectory.isEmpty else { return }

        let catalog = BundledSpeciesRepository()
        let speciesList: [Species]
        if let ids = request.speciesIDs, !ids.isEmpty {
            speciesList = try ids.map { id in
                try #require(
                    catalog.species(id: id),
                    """
                    Unknown species '\(id)'. Available: \
                    \(catalog.allSpecies().map(\.id).sorted().joined(separator: ", "))
                    """
                )
            }
        } else {
            // No ids named — the whole catalog. Owning "all" here rather than in
            // the lane keeps the species list in one place: the catalog itself.
            speciesList = catalog.allSpecies()
        }

        let root = URL(fileURLWithPath: request.outputDirectory, isDirectory: true)
        var total = 0

        for species in speciesList {
            // One directory per species, so a catalog-wide run doesn't pile 140
            // files into one folder and switching species never mixes two
            // creatures' carousels together.
            let directory = root.appending(path: species.id)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let carousel = Carousel(
                species: species,
                // A per-species name only applies to a single-species export;
                // a catalog run names each creature after its own species.
                creatureName: (speciesList.count == 1 ? request.creatureName : nil)
                    ?? Carousel.displayName(species)
            )

            var written: [String] = []
            for frame in Frame.allCases {
                for format in ShareCardFormat.allCases {
                    let image = try #require(
                        render(carousel.card(for: frame), format: format),
                        "no image rendered for \(species.id) \(frame.filename) at \(format.rawValue)"
                    )
                    let data = try #require(
                        image.pngData(),
                        "PNG encoding failed for \(species.id) \(frame.filename)"
                    )
                    let name = "\(frame.filename)-\(format.rawValue).png"
                    try data.write(to: directory.appending(path: name))
                    written.append(name)
                }
            }
            total += written.count
            print("Exported \(written.count) cards → \(species.id)/")
        }

        print("Exported \(total) marketing cards across \(speciesList.count) species to \(root.path)")
    }

    @MainActor
    private func render(_ card: Carousel.Card, format: ShareCardFormat) -> UIImage? {
        let view: AnyView
        switch card {
        case let .progress(data):
            view = AnyView(TankProgressCard(data: data, format: format))
        case let .portrait(record, stageIndex, scene):
            view = AnyView(CreaturePortraitCard(
                record: record,
                stageIndex: stageIndex,
                scene: scene,
                format: format
            ))
        case let .roster(creatures):
            view = AnyView(CreatureRosterCard(creatures: creatures, format: format))
        }
        // Pin the locale: the cards read it from the environment, and the
        // exporting simulator's locale is otherwise whatever it happens to be —
        // the first export came out with narrow-space group separators
        // ("40 000") because of it. These are assets for an en-US audience.
        let renderer = ImageRenderer(
            content: AnyView(
                view
                    .environment(\.locale, Locale(identifier: "en_US"))
                    // Pinned for the same reason the locale is: the cards follow
                    // the appearance now, and `ImageRenderer` inherits none — so
                    // without this the deck would take whatever SwiftUI defaults
                    // to. Dark is the deliberate pick for marketing: it is the
                    // richer, more saturated read of every journey palette, and
                    // a carousel wants to look like one set rather than like
                    // whatever the exporting machine was set to.
                    .environment(\.colorScheme, .dark)
            )
        )
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Numbered so the exported filenames sort into carousel order in Finder
    /// and in an upload picker — the order the slides are posted in.
    enum Frame: String, CaseIterable, Sendable {
        case day1
        case day3
        case day5
        case day7Mature
        case roster

        var filename: String {
            switch self {
            case .day1:       return "01-day1"
            case .day3:       return "02-day3"
            case .day5:       return "03-day5"
            case .day7Mature: return "04-day7-mature"
            case .roster:     return "05-roster"
            }
        }
    }
}

// MARK: - The carousel (non-isolated; pure value construction)

/// Builds the five carousel frames for one species. A first tank throughout
/// (15 logs / 40,000 steps — the pacing a new installer actually sees), walked
/// from its first stage to its last so the frames read as one creature growing
/// up rather than five unrelated screenshots.
struct Carousel {

    let species: Species
    let creatureName: String

    enum Card {
        case progress(TankProgressShareData)
        case portrait(GalleryRecord, stageIndex: Int, scene: JourneyScene?)
        case roster([CreatureRosterCard.RosterCreature])
    }

    /// Tank #1 budgets.
    private let waterBudget = 15
    private let stepBudget = 40_000

    /// The water every frame in this species' carousel is drawn on — its
    /// theme's default journey, the scene a new installer would actually be
    /// given for that biome.
    ///
    /// Carried at the carousel level rather than per frame so the five cards
    /// read as one tank across a week: the journey holds while the steps
    /// fraction climbs, which walks the keyframe's hue ramp and thickens the
    /// particle field frame by frame. A per-frame journey would make the
    /// carousel five different tanks.
    private var journey: Journey {
        BundledJourneyRepository().defaultJourney(for: species.theme)
    }

    /// One water segment per stage transition — the same shape a real tank
    /// snapshots at creation, so the exported bar has the density the app
    /// would actually draw for this species.
    private var waterSegments: Int { max(1, species.growthStages.count - 1) }

    func card(for frame: MarketingCardExportTests.Frame) -> Card {
        switch frame {
        case .day1:
            return .progress(progress(day: 1, water: 2, steps: 6_400, todayWater: 2, todaySteps: 6_400))
        case .day3:
            return .progress(progress(day: 3, water: 7, steps: 19_100, todayWater: 3, todaySteps: 7_250))
        case .day5:
            return .progress(progress(day: 5, water: 12, steps: 31_800, todayWater: 3, todaySteps: 8_020))
        case .day7Mature:
            return .portrait(
                maturedRecord,
                stageIndex: max(0, species.growthStages.count - 1),
                // Terminal: the trophy shows the water the creature matured in.
                scene: JourneyScene(journey: journey, progress: 1)
            )
        case .roster:
            return .roster(roster)
        }
    }

    /// The stage a given water count lands on — the app's own rule (segment
    /// crossings advance the creature one stage, clamped to the species's
    /// ladder). Derived rather than hardcoded so any species in the catalog
    /// exports coherent frames: a 3-stage octopus advances twice across the
    /// tank, a 7-stage moray six times.
    private func stageIndex(forWater logs: Int) -> Int {
        let segment = min(waterSegments, (logs * waterSegments) / waterBudget)
        return max(0, min(species.growthStages.count - 1, segment))
    }

    private func progress(
        day: Int,
        water: Int,
        steps: Int,
        todayWater: Int,
        todaySteps: Int?
    ) -> TankProgressShareData {
        TankProgressShareData(
            creatureName: creatureName,
            species: species,
            theme: species.theme,
            stageIndex: stageIndex(forWater: water),
            dayNumber: day,
            waterLogCount: water,
            waterBudget: waterBudget,
            waterSegmentsPerBar: waterSegments,
            stepDelta: steps,
            stepBudget: stepBudget,
            // Every v1 journey is a 5-segment steps bar.
            stepsSegmentsPerBar: 5,
            todayWaterLogs: todayWater,
            todaySteps: todaySteps,
            scene: JourneyScene(
                journey: journey,
                progress: Double(steps) / Double(stepBudget)
            )
        )
    }

    private var maturedRecord: GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "CA9D0000-0000-0000-0000-000000000001")!,
            tankID: UUID(uuidString: "CA9D0000-0000-0000-0000-0000000000A1")!,
            tankOrdinal: 1,
            creatureName: creatureName,
            species: species,
            theme: species.theme,
            startedAt: Date(timeIntervalSince1970: 1_778_025_600),
            completedAt: Date(timeIntervalSince1970: 1_778_630_400),
            daysToComplete: 7,
            totalSteps: 41_600,
            totalWaterLogs: waterBudget,
            seed: 0
        )
    }

    /// A species id rendered as a human name — the ids are kebab-case
    /// (`gulper-eel`), so capitalizing alone gives "Gulper-Eel".
    static func displayName(_ species: Species) -> String {
        species.id.replacingOccurrences(of: "-", with: " ").capitalized
    }

    /// The closing slide: the exported species alongside a spread of others from
    /// the catalog, so the grid shows the biome variety the collection loop is
    /// selling rather than six copies of one creature.
    private var roster: [CreatureRosterCard.RosterCreature] {
        let catalog = BundledSpeciesRepository()
        // Only species whose hero art has actually shipped. These cards are
        // marketing assets, so a species still on its `symbolPlaceholder`
        // would put a grey SF Symbol in the middle of a carousel slide — the
        // in-app fallback is correct, but it is not something to publish.
        // Satoyama's five remaining and Amazon's seven art-less species are the
        // current absentees; they join the round-robin automatically as their
        // heroes land, with no change needed here — the filter asks the
        // resolver rather than consulting a list. (The angelfish is an Amazon
        // species that has always been in: only its theme moved.)
        let remaining = catalog.allSpecies()
            .filter { $0.id != species.id && $0.uiImage(.hero) != nil }

        // Round-robin across the themes rather than sorting BY theme: sorting
        // groups them, so taking the first five lands five species from
        // whichever biome sorts first (the initial version returned an all-
        // deep-sea grid). Rotating takes one per biome per pass, which is the
        // variety the slide is meant to show.
        var byTheme = SpeciesTheme.allCases.map { theme in
            remaining.filter { $0.theme == theme }
        }
        var others: [Species] = []
        while others.count < 5, byTheme.contains(where: { !$0.isEmpty }) {
            for index in byTheme.indices where others.count < 5 {
                if !byTheme[index].isEmpty { others.append(byTheme[index].removeFirst()) }
            }
        }

        return ([species] + others).enumerated().map { index, species in
            .init(
                id: UUID(uuidString: "CA9D0000-0000-0000-0000-\(String(format: "%012d", index + 100))")!,
                // The exported creature keeps its name; the supporting cast is
                // labelled by species, which is what an un-named catalog entry
                // would read as anyway.
                name: index == 0 ? creatureName : Self.displayName(species),
                species: species
            )
        }
    }
}
#endif
