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

    @Test(arguments: Variant.allCases, Theme.allCases)
    func complication(variant: Variant, theme: Theme) {
        // `@Test(arguments:)` supports at most two collections, so the family
        // axis loops inside the test.
        for family in Family.allCases {
            let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
            let view = TankComplicationView(entry: Self.entry(variant.snapshot))
                .content(for: family.widgetFamily)
                .preferredColorScheme(theme.colorScheme)
            let host = UIHostingController(rootView: view)
            host.overrideUserInterfaceStyle = theme.uiStyle
            assertSnapshot(
                of: host,
                as: .image(
                    on: ViewImageConfig(safeArea: .zero, size: family.size, traits: traits),
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    traits: traits
                ),
                named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)"
            )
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
        let goldfish = BundledSpeciesRepository.shared.species(id: "goldfish")!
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
            waterLogs: (0 ..< 6).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02X", i))")!,
                    loggedAt: Date(timeIntervalSince1970: TimeInterval(i))
                )
            },
            completedAt: nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 20_000,
            todayWaterCount: 3,
            dayNumber: 2,
            creaturesRaised: 1,
            daysActive: 2,
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
    }
}
#endif
