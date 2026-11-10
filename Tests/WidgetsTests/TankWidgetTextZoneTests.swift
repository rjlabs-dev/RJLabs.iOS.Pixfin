#if canImport(UIKit)
import AppDependencies
import CoreGraphics
import Foundation
import Models
import SharedUI
import Testing
import WidgetKit

@testable import Widgets

/// Where each system family of the widget draws its type, which is where the
/// water behind it (`GlanceWaterBackdrop`) thins its particles and bears them
/// clear of. The water itself, and the contrast its type keeps over it, are
/// shared with the watch and held in `GlanceWaterBackdropTests`; which water a
/// snapshot draws is `WatchTankSnapshotWaterTests`'.
@MainActor
struct TankWidgetTextZoneTests {

    @Test("each family's text zone is where its layout puts the words")
    func textZonesFollowTheLayouts() {
        let running = TankWidgetView(entry: TankWidgetEntry(date: Self.date, snapshot: Self.runningSnapshot))
        #expect(running.textZone(for: .systemSmall) == .bands)
        #expect(running.textZone(for: .systemLarge) == .bands)
        #expect(running.textZone(for: .systemMedium) == .trailingColumn)
        #expect(running.textZone(for: .systemExtraLarge) == .trailingColumn)

        // The empty state centres its line on every tile.
        let empty = TankWidgetView(entry: TankWidgetEntry(date: Self.date, snapshot: .empty))
        for family in [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge] {
            #expect(empty.textZone(for: family) == .center)
        }
    }

    /// The extra-large portrait tile is the large one's layout under a sky, so its
    /// words are in the large tile's bands with no sky, and under the waterline with
    /// one - the neutral sky of a reading that could not be had included.
    @Test("the portrait tile's words move under the sky when it draws one")
    func portraitTextZoneFollowsTheSky() {
        guard #available(iOS 27.0, *) else { return }
        let plain = TankWidgetView(entry: TankWidgetEntry(date: Self.date, snapshot: Self.runningSnapshot))
        #expect(plain.textZone(for: .systemExtraLargePortrait) == .bands)
        let sky = TankWidgetView(entry: TankWidgetEntry(
            date: Self.date, snapshot: Self.runningSnapshot, sprite: nil, weather: .unavailable
        ))
        #expect(sky.textZone(for: .systemExtraLargePortrait) == .belowSky)
        // The other families keep their zones whatever the weather.
        #expect(sky.textZone(for: .systemLarge) == .bands)
    }

    /// The particles are born where the words are not, so a fresh tank's handful
    /// cannot all land under them: beside the column on the medium and
    /// extra-large tiles, between the bands on the small and large, and above
    /// and below the empty state's line. Each region is where its zone's weight
    /// is under a half, which is its ramp's midpoint.
    @Test("the particles' open water is wherever the text zone is under half")
    func openWaterIsWhereTheWordsAreNot() {
        #expect(Self.matches(
            TankWidgetTextZone.trailingColumn.zones.openWater,
            [CGRect(x: 0, y: 0, width: 0.46, height: 1)]
        ))
        #expect(Self.matches(
            TankWidgetTextZone.bands.zones.openWater,
            [CGRect(x: 0, y: 0.28, width: 1, height: 0.46)]
        ))
        #expect(Self.matches(
            TankWidgetTextZone.belowSky.zones.openWater,
            [CGRect(x: 0, y: 0.51, width: 1, height: 0.24)]
        ))
        #expect(Self.matches(
            TankWidgetTextZone.center.zones.openWater,
            [CGRect(x: 0, y: 0, width: 1, height: 0.19), CGRect(x: 0, y: 0.81, width: 1, height: 0.19)]
        ))
    }

    // MARK: - Fixtures

    private static let date = Date(timeIntervalSince1970: 1_000)

    /// A first tank, freshly started.
    private static var runningSnapshot: WatchTankSnapshot {
        let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            growthSegmentsPerBar: max(1, goldfish.stageCount - 1),
            stepsSegmentsPerBar: 5
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 0,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: date
        )
    }

    /// Two lists of unit rects agree to within floating-point noise: the regions
    /// are computed from the zone's stops, so they land a hair off the literals.
    private static func matches(_ actual: [CGRect], _ expected: [CGRect]) -> Bool {
        guard actual.count == expected.count else { return false }
        return zip(actual, expected).allSatisfy { a, e in
            abs(a.minX - e.minX) < 0.0001 && abs(a.minY - e.minY) < 0.0001
                && abs(a.width - e.width) < 0.0001 && abs(a.height - e.height) < 0.0001
        }
    }
}
#endif
