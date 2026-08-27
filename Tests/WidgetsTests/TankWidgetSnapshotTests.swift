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
                let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
                let widget = TankWidgetView(entry: Self.entry(variant.snapshot))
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
                    named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)",
                    language: language
                )
            }
        }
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

    /// A goldfish (5-stage → 4 water segments / 5 steps segments) tank #1 at a
    /// given water-log count + lifetime step total, built directly so the
    /// derived bars/stage are deterministic.
    nonisolated static func snapshot(
        logs: Int,
        steps: Int,
        day: Int,
        completed: Bool
    ) -> WatchTankSnapshot {
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            waterSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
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
