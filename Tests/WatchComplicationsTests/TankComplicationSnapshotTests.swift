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
/// fine for layout coverage. Inline is a trivial `Label`, so only the two
/// layout-rich families are captured.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankComplicationSnapshotTests {

    /// Complications are the tightest canvases the app ships — the rectangular
    /// family packs a name, a day counter and two bars into 172×76 pt, with no
    /// room to grow if the localized copy runs long.
    ///
    /// Baselines land in `__Snapshots__/TankComplicationSnapshotTests/<language>/`.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func complication(variant: Variant, language: SnapshotLanguage) {
        // `@Test(arguments:)` takes at most two collections, so theme and family
        // loop inside. Japanese is captured in **one** theme: it's a text-fit
        // check, and fit doesn't depend on colour scheme — light/dark is already
        // covered in English. Widen `themes` to get the full product.
        let themes: [Theme] = language == .en ? Theme.allCases : [.light]
        for theme in themes {
            for family in Family.allCases {
                let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
                let view = TankComplicationView(entry: Self.entry(variant.snapshot))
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
                    named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)",
                    language: language
                )
            }
        }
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
            case .active: return TankComplicationSnapshotTests.activeSnapshot
            case .empty:  return .empty
            }
        }
    }
}

// MARK: - Fixtures

extension TankComplicationSnapshotTests {

    nonisolated static func entry(_ snapshot: WatchTankSnapshot) -> TankComplicationEntry {
        TankComplicationEntry(date: Date(timeIntervalSince1970: 1000), snapshot: snapshot)
    }

    nonisolated static var activeSnapshot: WatchTankSnapshot {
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
            completedAt: nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 20_000,
            tankWaterLogCount: 6,
            todayWaterCount: 3,
            dayNumber: 2,
            creaturesRaised: 1,
            daysActive: 2,
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
    }
}
#endif
