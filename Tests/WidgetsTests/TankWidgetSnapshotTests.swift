#if os(iOS)
import AppDependencies
import AppTesting
import Foundation
import Models
import SnapshotTesting
import SwiftUI
import Testing
import WidgetKit

@testable import Widgets

/// Snapshots of the home-screen tank widget, rendered on the iOS host with the
/// `widgetFamily` forced per family (the env value is read-only, so the view
/// exposes `content(for:)` / `background(for:)`). Each family is composed as
/// `background + content` to mirror what `containerBackground(for: .widget)`
/// draws at runtime — the gradient behind system families, clear behind
/// accessory ones. The system monochrome tint isn't applied here, so accessory
/// colours render full — fine for layout coverage.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankWidgetSnapshotTests {

    /// The widget is the strongest case for language coverage in the app: its
    /// canvas is fixed, so a caption that runs longer than English clips or
    /// truncates rather than reflowing. The day + growth-stage caption is the
    /// specific risk — stage names localize to noticeably longer strings (e.g.
    /// `Leptocephalus` → `レプトケファルス`) inside the small family's width.
    ///
    /// Baselines land in `__Snapshots__/TankWidgetSnapshotTests/<language>/`, so
    /// the image name only has to describe the family / variant / theme.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func widget(variant: Variant, language: SnapshotLanguage) {
        // `@Test(arguments:)` takes at most two collections, so theme and family
        // loop inside. Japanese is captured in **one** theme: it's a text-fit
        // check, and fit doesn't depend on colour scheme — light/dark is already
        // covered in English. See `SnapshotLanguage.themes`.
        for theme in language.themes {
            for family in Family.allCases {
                assertWidget(
                    variant.snapshot,
                    family: family,
                    theme: theme,
                    language: language,
                    named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)"
                )
            }
        }
    }

    /// The creature name is the only string the widget draws with no length
    /// ceiling: it is user data, and its default is the localized species name,
    /// which is already long enough to ellipse on the *widest* canvas the widget
    /// ships - an unnamed blacktip reef shark rendered as "Blacktip reef sh…" on
    /// extra-large. The matrix above can't catch that: its fixture is named
    /// "Goldie", which fits everywhere.
    ///
    /// The fixture is the worst case rather than the reported one, because a
    /// fit test that renders the *second*-longest string can pass while the
    /// longest still clips. Across all nine catalogs that is the German peacock
    /// mantis shrimp, "Pfauen-Fangschreckenkrebs" - 25 characters, six more than
    /// the shark, and harder again because a German compound is one unbreakable
    /// word where the English name has two spaces to wrap at. Anything that
    /// survives this survives every other name in the catalog.
    ///
    /// One language and one theme, then: the language is picked by where the
    /// worst case lives rather than by coverage, and wrapping doesn't vary by
    /// colour scheme. The per-locale fit of ordinary-length copy is what the
    /// matrix's own language axis already covers.
    @Test("the longest species name in any catalog wraps instead of truncating",
          arguments: Family.allCases)
    func longName(family: Family) {
        assertWidget(
            Self.snapshot(
                logs: 0,
                steps: 0,
                day: 1,
                completed: false,
                speciesID: "mantis-shrimp",
                name: ""
            ),
            family: family,
            theme: .light,
            language: .de,
            named: "\(family.rawValue)-longName-\(Theme.light.label)"
        )
    }

    /// Renders one family the way WidgetKit's container would - the background
    /// under the content - into the language's baseline directory. Source
    /// location is forwarded so a failure points at the calling test, and so the
    /// caller's `#function` keeps naming the baseline file.
    private func assertWidget(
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
        let widget = TankWidgetView(entry: Self.entry(snapshot))
        let view = ZStack {
            widget.widgetBackground(for: family.widgetFamily)
            widget.content(for: family.widgetFamily)
        }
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

    /// The snapshot matrix is the only place that enumerates families besides
    /// the widget configuration itself, and nothing else ties the two together
    /// - a family can be given a layout in `TankWidgetView` and still never be
    /// offered, which is how `systemExtraLarge` stayed unavailable on iPad. This
    /// fails in both directions: an undeclared family, and a declared one with
    /// no baseline.
    @Test("every shipped family has a snapshot baseline")
    func familyCoverage() {
        #expect(Set(Family.allCases.map(\.widgetFamily)) == Set(TankWidget.supportedFamilies))
    }

    enum Family: String, CaseIterable, Sendable {
        case small, medium, large, extraLarge, circular, rectangular, inline

        var widgetFamily: WidgetFamily {
            switch self {
            case .small:       return .systemSmall
            case .medium:      return .systemMedium
            case .large:       return .systemLarge
            case .extraLarge:  return .systemExtraLarge
            case .circular:    return .accessoryCircular
            case .rectangular: return .accessoryRectangular
            case .inline:      return .accessoryInline
            }
        }

        /// iPhone widget sizes, except `extraLarge` - that family exists only on
        /// iPad, so it takes the 13" iPad's own dimensions. It is the widest
        /// canvas the widget ships and therefore where a long localized name or
        /// stage caption is *least* likely to clip, but the check is worth
        /// having on the one family whose layout has no smaller sibling.
        var size: CGSize {
            switch self {
            case .small:       return CGSize(width: 158, height: 158)
            case .medium:      return CGSize(width: 338, height: 158)
            case .large:       return CGSize(width: 354, height: 382)
            case .extraLarge:  return CGSize(width: 752, height: 364)
            case .circular:    return CGSize(width: 76, height: 76)
            case .rectangular: return CGSize(width: 172, height: 76)
            case .inline:      return CGSize(width: 172, height: 26)
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case empty, early, midGrowth, completed

        var snapshot: WatchTankSnapshot {
            switch self {
            case .empty:     return .empty
            case .early:     return TankWidgetSnapshotTests.snapshot(logs: 2,  steps: 12_000, day: 1, completed: false)
            case .midGrowth: return TankWidgetSnapshotTests.snapshot(logs: 8,  steps: 28_000, day: 3, completed: false)
            case .completed: return TankWidgetSnapshotTests.snapshot(logs: 15, steps: 40_000, day: 5, completed: true)
            }
        }
    }
}

// MARK: - Fixtures

extension TankWidgetSnapshotTests {

    nonisolated static func entry(_ snapshot: WatchTankSnapshot) -> TankWidgetEntry {
        TankWidgetEntry(date: Date(timeIntervalSince1970: 1000), snapshot: snapshot)
    }

    /// A tank #1 at a given water-log count + lifetime step total, built
    /// directly so the derived bars/stage are deterministic. Defaults to a
    /// goldfish (5-stage → 4 water segments / 5 steps segments) named "Goldie".
    ///
    /// An empty `name` is not a degenerate fixture - it is the state a tank is
    /// actually in until the user renames the creature, and the view falls back
    /// to the localized species name there.
    nonisolated static func snapshot(
        logs: Int,
        steps: Int,
        day: Int,
        completed: Bool,
        speciesID: String = "goldfish",
        name: String = "Goldie"
    ) -> WatchTankSnapshot {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: "freshwater-drift",
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: name,
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            tankWaterLogCount: logs,
            todayWaterCount: min(logs, 3),
            dayNumber: day,
            creaturesRaised: completed ? 1 : 0,
            daysActive: day,
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
    }
}
#endif
