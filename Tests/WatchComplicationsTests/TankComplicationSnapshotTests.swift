#if os(iOS)
import AppDependencies
import AppTesting
import Foundation
import Models
import SnapshotTesting
import SwiftUI
import Testing
import WidgetKit

@testable import WatchComplications

/// Snapshots of the tank complication views, rendered on the iOS host with the
/// `widgetFamily` environment forced per accessory family (swift-snapshot-testing
/// has no watchOS path). These catch layout + content regressions; the system
/// complication tint/vibrancy is not applied here, so colours render full —
/// fine for layout coverage. Inline is a single `Label`, chosen between two
/// lengths by `ViewThatFits`, and the Lock Screen draws the same view
/// (`TankAccessory.Inline`), whose baselines cover it in every language - so
/// only the two layout-rich families are captured here.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankComplicationSnapshotTests {

    /// Complications are the tightest canvases the app ships — the rectangular
    /// family packs a name, a day counter, the tank's bar and today's walk into
    /// 172×76 pt, with no room to grow if the localized copy runs long.
    ///
    /// The running tank carries today's walk partway to its goal, so both families
    /// draw it in every language: the ring is today's, and the rectangular family
    /// says "Today 2,900 / 4,800" under the tank's bar.
    ///
    /// Baselines land in `__Snapshots__/TankComplicationSnapshotTests/<language>/`.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func complication(variant: Variant, language: SnapshotLanguage) {
        // `@Test(arguments:)` takes at most two collections, so theme and family
        // loop inside. Japanese is captured in **one** theme: it's a text-fit
        // check, and fit doesn't depend on colour scheme — light/dark is already
        // covered in English. See `SnapshotLanguage.themes`.
        for theme in language.themes {
            for family in Family.allCases {
                assertComplication(
                    variant.snapshot,
                    family: family,
                    theme: theme,
                    language: language,
                    named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)"
                )
            }
        }
    }

    /// Today's goal met: the ring is full with a check in it, and the rectangular
    /// family's third line reads "Goal met" in place of the count. One look, in
    /// English and one theme; the Lock Screen draws the same views, whose met
    /// variant covers the words in every language.
    @Test("a met goal fills the ring with a check and says Goal met", arguments: Family.allCases)
    func goalMet(family: Family) {
        assertComplication(
            Self.snapshot(walk: Self.walk(steps: 6_200, goal: 5_500)),
            family: family,
            theme: .light,
            language: .en,
            named: "\(family.rawValue)-goalMet-\(Theme.light.label)"
        )
    }

    /// A running tank whose phone has read no walk - no step access, or a fresh
    /// install before its first read - draws what the complication drew before
    /// there was a walk: the ring is the tank's steps, and the rectangular family
    /// keeps its two rows. The matrix's running tank carries a walk, so this is the
    /// one look at the fallback.
    @Test("a running tank with no walk keeps the tank's ring and bar", arguments: Family.allCases)
    func noWalk(family: Family) {
        assertComplication(
            Self.snapshot(walk: nil),
            family: family,
            theme: .light,
            language: .en,
            named: "\(family.rawValue)-noWalk-\(Theme.light.label)"
        )
    }

    /// Renders one family into the language's baseline directory. Source location
    /// is forwarded so a failure points at the calling test, and so the caller's
    /// `#function` keeps naming the baseline file.
    private func assertComplication(
        _ snapshot: WatchTankSnapshot,
        family: Family,
        theme: Theme,
        language: SnapshotLanguage,
        named name: String,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
        let view = TankComplicationView(entry: Self.entry(snapshot))
            .content(for: family.widgetFamily)
            .snapshotLanguage(language)
            .preferredColorScheme(theme.colorScheme)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = theme.uiStyle
        assertSnapshot(
            of: host,
            as: .image(
                on: ViewImageConfig(safeArea: .zero, size: family.size, traits: traits),
                traits: traits
            ),
            named: name,
            language: language,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }

    enum Family: String, CaseIterable, Sendable {
        case circular, rectangular

        var widgetFamily: WidgetFamily {
            switch self {
            case .circular:    return .accessoryCircular
            case .rectangular: return .accessoryRectangular
            }
        }

        var size: CGSize {
            switch self {
            case .circular:    return CGSize(width: 58, height: 58)
            case .rectangular: return CGSize(width: 172, height: 76)
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case active, empty

        var snapshot: WatchTankSnapshot {
            switch self {
            // "Today 2,900 / 4,800": the ring partway round, about 20 minutes left.
            case .active: return TankComplicationSnapshotTests.snapshot(
                walk: TankComplicationSnapshotTests.walk(steps: 2_900, goal: 4_800)
            )
            case .empty:  return .empty
            }
        }
    }
}

// MARK: - Fixtures

extension TankComplicationSnapshotTests {

    /// The instant every entry is drawn for.
    nonisolated static let entryDate = Date(timeIntervalSince1970: 1000)

    nonisolated static func entry(_ snapshot: WatchTankSnapshot) -> TankComplicationEntry {
        TankComplicationEntry(date: entryDate, snapshot: snapshot)
    }

    /// Today's walk on the entry's own day, as the provider would have carried it there.
    nonisolated static func walk(steps: Int, goal: Int) -> DailyWalk {
        DailyWalk(day: DayKey(entryDate), steps: steps, goal: goal)
    }

    /// A goldfish named "Goldie" on day 2 of a first tank, 20,000 steps in - half
    /// its bar - with today's walk as given.
    nonisolated static func snapshot(walk: DailyWalk?) -> WatchTankSnapshot {
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            completedAt: nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 20_000,
            dailyWalk: walk,
            dayNumber: 2,
            creaturesRaised: 1,
            daysActive: 2,
            generatedAt: entryDate
        )
    }
}
#endif
