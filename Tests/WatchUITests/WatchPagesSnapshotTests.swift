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
/// layout + content regressions (today's ring, the tank's bar, the empty state,
/// the day + stage caption); the chrome is iOS's rendering of the SwiftUI, not
/// pixel-accurate watchOS — that would need a watchOS-sim render path the
/// library doesn't have.
///
/// The glance draws over the tank's own water, and its water is a still frame,
/// so its particles are in these baselines, as the widget's are. The page pins
/// its appearance dark, as the wrist has no other, so a Light render here draws
/// what a Dark one does.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WatchPagesSnapshotTests {

    static let watchSize = CGSize(width: 198, height: 242)

    /// The 40 mm watch's display, the smallest watchOS 26 runs on.
    static let smallestWatchSize = CGSize(width: 162, height: 197)

    // The watch face is a fixed 198×242 pt with no scrolling, so copy that runs
    // longer than English clips instead of reflowing. The two-line empty state
    // ("No active tank. / Start one on your iPhone.") and the day + stage caption
    // are the specific risks. Baselines land in
    // `__Snapshots__/WatchPagesSnapshotTests/<language>/`.
    //
    // Japanese is captured in **one** theme: it's a text-fit check, and fit
    // doesn't depend on colour scheme — light/dark is already covered in English.
    // See `SnapshotLanguage.themes`.
    //
    // The running tank carries today's walk partway to its goal, so every language
    // draws the ring as today's with the tank's bar under it. The glance draws no
    // words for the walk, so a met goal and no walk at all need one look each.

    @Test(arguments: GlanceVariant.allCases, SnapshotLanguage.allCases)
    func tankGlancePage(variant: GlanceVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            assertGlance(
                variant.state,
                theme: theme,
                language: language,
                named: "\(variant.rawValue)-\(theme.label)"
            )
        }
    }

    /// Today's goal met: the ring full, with a check in it, over the tank's bar.
    @Test("a met goal fills the ring with a check, over the tank's bar")
    func goalMet() {
        assertGlance(
            .init(snapshot: Self.activeSnapshot(walk: Self.walk(steps: 6_200, goal: 5_500))),
            theme: .light,
            language: .en,
            named: "goalMet-\(Theme.light.label)"
        )
    }

    /// A running tank whose phone has read no walk - no step access, or a fresh
    /// install before its first read - draws what the glance drew before there was
    /// one: the ring is the tank's steps, and there is no bar under it. The matrix's
    /// running tank carries a walk, so this is the one look at the fallback.
    @Test("a running tank with no walk keeps the tank's ring and draws no bar")
    func noWalk() {
        assertGlance(
            .init(snapshot: Self.activeSnapshot(walk: nil)),
            theme: .light,
            language: .en,
            named: "noWalk-\(Theme.light.label)"
        )
    }

    /// The water on a journey the matrix's Freshwater bubbles do not exercise: an
    /// angelfish in the flooded forest, under canopy shafts with winged seeds
    /// spinning down through them, kept clear of the name and the caption.
    @Test("the glance draws its tank's journey, rays and particles included")
    func journeyWater() {
        assertGlance(
            .init(snapshot: Self.activeSnapshot(
                speciesID: "angelfish",
                journeyID: "flooded-forest",
                walk: Self.walk(steps: 2_900, goal: 4_800)
            )),
            theme: .light,
            language: .en,
            named: "floodedForest-\(Theme.light.label)"
        )
    }

    /// The wrist lowered: the always-on display. The water goes, and the creature,
    /// the ring and the words stay on black.
    ///
    /// Dark, because with no water the host's own background shows through, and
    /// only a dark host's is the black the wrist draws there.
    @Test("with the wrist lowered the water goes and the glance stays")
    func wristLowered() {
        assertGlance(
            GlanceVariant.active.state,
            theme: .dark,
            language: .en,
            isLuminanceReduced: true,
            named: "active-\(Theme.dark.label)"
        )
    }

    /// The running tank on the 40 mm watch, 162 × 197 pt, in Italian, whose caption
    /// is the longest the fixture's stage has ("Giorno 2 · Giovanile").
    ///
    /// A look at the layout rather than a measurement of the fit: the host draws the
    /// type and the ring larger than a watch does (a 58 pt ring here against the
    /// 40 mm watch's 42 pt), and a real page loses the top of the display to the
    /// time. The fit itself is the arithmetic on `TankGlancePage.tankBar`.
    @Test("the glance fits the smallest watch")
    func smallestWatch() {
        assertGlance(
            GlanceVariant.active.state,
            theme: .light,
            language: .it,
            size: Self.smallestWatchSize,
            named: "active-\(Theme.light.label)"
        )
    }

    /// Renders the glance into the language's baseline directory. Source location is
    /// forwarded so a failure points at the calling test, and so the caller's
    /// `#function` keeps naming the baseline file.
    private func assertGlance(
        _ state: WatchAppFeature.State,
        theme: Theme,
        language: SnapshotLanguage,
        size: CGSize = WatchPagesSnapshotTests.watchSize,
        isLuminanceReduced: Bool = false,
        named name: String,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertSnapshot(
            of: Self.host(
                TankGlancePage(store: Self.store(state))
                    .environment(\.isLuminanceReduced, isLuminanceReduced)
                    .snapshotLanguage(language),
                theme: theme
            ),
            as: Self.strategy(theme: theme, size: size),
            named: name,
            language: language,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }
}

// MARK: - Host + strategy

extension WatchPagesSnapshotTests {

    static func host(_ page: some View, theme: Theme) -> UIViewController {
        let host = UIHostingController(rootView: page.preferredColorScheme(theme.colorScheme).snapshotGlassDisabled())
        host.overrideUserInterfaceStyle = theme.uiStyle
        return host
    }

    static func strategy(theme: Theme, size: CGSize = watchSize) -> Snapshotting<UIViewController, UIImage> {
        let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
        return .image(
            on: ViewImageConfig(safeArea: .zero, size: size, traits: traits),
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
        /// A goldfish halfway through its tank (a juvenile), with today's walk
        /// partway to its goal: "Today 2,900 / 4,800", the ring a little past half.
        case active
        /// No active tank.
        case empty

        var state: WatchAppFeature.State {
            switch self {
            case .active: return .init(snapshot: activeSnapshot(walk: walk(steps: 2_900, goal: 4_800)))
            case .empty:  return .init(snapshot: emptySnapshot)
            }
        }
    }

    /// Today's walk, drawn as it is: the store reads no clock, so the glance carries
    /// nothing onto another day.
    nonisolated static func walk(steps: Int, goal: Int) -> DailyWalk {
        DailyWalk(day: DayKey(Date(timeIntervalSince1970: 1000)), steps: steps, goal: goal)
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

    /// A creature named "Goldie" on day 2 of a first tank, 20,000 steps in - half its
    /// bar - with today's walk as given: a goldfish in its biome's default journey
    /// unless told otherwise.
    nonisolated static func activeSnapshot(
        speciesID: String = "goldfish",
        journeyID: String = "freshwater-drift",
        walk: DailyWalk?
    ) -> WatchTankSnapshot {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journeyID,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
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
            generatedAt: Date(timeIntervalSince1970: 1000)
        )
    }
}
#endif
