#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import WatchUI

/// Snapshots of the watch glance.
///
/// swift-snapshot-testing has no watchOS image strategy, so the watch views are
/// rendered on the **iOS host** at a 45 mm-watch frame (198×242 pt). These catch
/// layout + content regressions (the steps ring, the empty state, the day +
/// stage caption); the chrome is iOS's rendering of the SwiftUI, not
/// pixel-accurate watchOS — that would need a watchOS-sim render path the
/// library doesn't have.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WatchPagesSnapshotTests {

    static let watchSize = CGSize(width: 198, height: 242)

    // The watch face is a fixed 198×242 pt with no scrolling, so copy that runs
    // longer than English clips instead of reflowing. The two-line empty state
    // ("No active tank. / Start one on your iPhone.") and the day + stage caption
    // are the specific risks. Baselines land in
    // `__Snapshots__/WatchPagesSnapshotTests/<language>/`.
    //
    // Japanese is captured in **one** theme: it's a text-fit check, and fit
    // doesn't depend on colour scheme — light/dark is already covered in English.
    // See `SnapshotLanguage.themes`.

    @Test(arguments: GlanceVariant.allCases, SnapshotLanguage.allCases)
    func tankGlancePage(variant: GlanceVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            assertSnapshot(
                of: Self.host(
                    TankGlancePage(store: Self.store(variant.state)).snapshotLanguage(language),
                    theme: theme
                ),
                as: Self.strategy(theme: theme),
                named: "\(variant.rawValue)-\(theme.label)",
                language: language
            )
        }
    }
}

// MARK: - Host + strategy

extension WatchPagesSnapshotTests {

    static func host(_ page: some View, theme: Theme) -> UIViewController {
        let host = UIHostingController(rootView: page.preferredColorScheme(theme.colorScheme).snapshotGlassDisabled())
        host.overrideUserInterfaceStyle = theme.uiStyle
        return host
    }

    static func strategy(theme: Theme) -> Snapshotting<UIViewController, UIImage> {
        let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
        return .image(
            on: ViewImageConfig(safeArea: .zero, size: watchSize, traits: traits),
            traits: traits
        )
    }

    static func store(_ state: WatchAppFeature.State) -> StoreOf<WatchAppFeature> {
        withDependencies {
            $0.watchSyncService = InertWatchSyncService()
        } operation: {
            Store(initialState: state) { WatchAppFeature() }
        }
    }
}

// MARK: - Variants + fixtures

extension WatchPagesSnapshotTests {

    enum GlanceVariant: String, CaseIterable, Sendable {
        /// A goldfish mid-progress (fry stage, a partially-filled ring).
        case active
        /// No active tank.
        case empty

        var state: WatchAppFeature.State {
            switch self {
            case .active: return .init(snapshot: activeSnapshot)
            case .empty:  return .init(snapshot: emptySnapshot)
            }
        }
    }

    nonisolated static var emptySnapshot: WatchTankSnapshot {
        WatchTankSnapshot(
            tank: nil,
            currentLifetimeSteps: 0,
            dayNumber: 0,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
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
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            completedAt: nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 20_000,
            dayNumber: 2,
            creaturesRaised: 1,
            daysActive: 2,
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
    }
}
#endif
