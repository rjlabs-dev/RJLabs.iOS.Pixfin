#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import Models
import SnapshotTesting
import Sharing
import SwiftUI
import Testing
import UIKit

@testable import Tank

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankFeatureSnapshotTests {

    /// Empty state — no tank yet. The CTA opens the new-tank flow. Simplest
    /// surface to snapshot since there's no ScrollView and no @Shared
    /// dependency for the layout.
    @Test(arguments: Theme.allCases)
    func snapshotEmptyState(theme: Theme) {
        for device in DeviceConfig.allCases {
            let view = EmptyStateView(onCreateTapped: {})
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "empty-\(theme.label)-\(device.label)"
            )
        }
    }

    /// Active state — a first tank in progress: quick-stat pills, mood line,
    /// scene card, water + steps bars, and the action buttons. The live
    /// SpriteKit scene is replaced by a static placeholder (Metal doesn't
    /// render through the snapshot path), and the extracted
    /// `ActiveTankScreenContent` snapshots via `.sizeThatFits` so the full
    /// `ScrollView` content is captured at each device width.
    @Test(arguments: Theme.allCases)
    func snapshotActiveState(theme: Theme) {
        for device in DeviceConfig.allCases {
            let tank = Self.activeTank()
            let store = Self.store(currentTank: tank)
            let view = ActiveTankScreenContent(store: store, tank: tank, now: Self.fixedNow) {
                ScenePlaceholder()
            }
            .frame(width: device.width)
            .background(.background)
            .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "active-\(theme.label)-\(device.label)"
            )
        }
    }

    /// Completed state — matured creature, celebration header, framed scene
    /// card, the per-tank stats grid, and the "Start a new tank" / share CTAs.
    /// Rendered with `reduceMotion: true` so the entrance + trophy-gleam
    /// animations are settled (deterministic) and the static scene placeholder
    /// stands in for the live scene.
    @Test(arguments: Theme.allCases)
    func snapshotCompletedState(theme: Theme) {
        for device in DeviceConfig.allCases {
            let tank = Self.completedTank()
            let store = Self.store(
                currentTank: tank,
                galleryRecords: [Self.galleryRecord(for: tank)],
                reduceMotion: true
            )
            let view = CompletedTankScreenContent(store: store, tank: tank) {
                ScenePlaceholder()
            }
            .frame(width: device.width)
            .background(.background)
            .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "completed-\(theme.label)-\(device.label)"
            )
        }
    }

    /// iPad-fill layout (active) — when a real viewport height is threaded in
    /// via `minContentHeight`, the scene card flexes to consume the leftover
    /// vertical space instead of floating at its ~280pt ideal with the lower
    /// canvas empty. Rendered on a fixed tall canvas (the iPad case the change
    /// targets) with the pin matching the canvas so the fill path is exercised;
    /// the bars + buttons should sit at the bottom under a much taller scene.
    @Test(arguments: Theme.allCases)
    func snapshotActiveStateFillsCanvas(theme: Theme) {
        let width = DeviceConfig.iPad.width
        let height: CGFloat = 1180
        let tank = Self.activeTank()
        let store = Self.store(currentTank: tank)
        let view = ActiveTankScreenContent(
            store: store,
            tank: tank,
            now: Self.fixedNow,
            minContentHeight: height
        ) {
            ScenePlaceholder()
        }
        .frame(width: width)
        .background(.background)
        .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
        .environment(\.colorScheme, theme.colorScheme)

        assertSnapshot(
            of: view,
            as: .image(
                layout: .fixed(width: width, height: height),
                traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
            ),
            named: "active-filled-\(theme.label)-iPad"
        )
    }

    /// iPad-fill layout (completed) — same flex behavior on the celebration
    /// screen: the framed scene card grows to fill the tall canvas while the
    /// header, stats grid, and CTAs keep their natural size. `reduceMotion` so
    /// the entrance + gleam animations render settled.
    @Test(arguments: Theme.allCases)
    func snapshotCompletedStateFillsCanvas(theme: Theme) {
        let width = DeviceConfig.iPad.width
        let height: CGFloat = 1180
        let tank = Self.completedTank()
        let store = Self.store(
            currentTank: tank,
            galleryRecords: [Self.galleryRecord(for: tank)],
            reduceMotion: true
        )
        let view = CompletedTankScreenContent(
            store: store,
            tank: tank,
            minContentHeight: height
        ) {
            ScenePlaceholder()
        }
        .frame(width: width)
        .background(.background)
        .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
        .environment(\.colorScheme, theme.colorScheme)

        assertSnapshot(
            of: view,
            as: .image(
                layout: .fixed(width: width, height: height),
                traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
            ),
            named: "completed-filled-\(theme.label)-iPad"
        )
    }
}

// MARK: - Fixtures

/// Deterministic stand-in for the live SpriteKit scene, which doesn't render
/// through the snapshot path. Fills the scene slot so the surrounding chrome
/// lays out exactly as it does in the app.
private struct ScenePlaceholder: View {
    var body: some View {
        Rectangle().fill(Color.secondary.opacity(0.18))
    }
}

extension TankFeatureSnapshotTests {

    static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 5; c.day = 10
        c.hour = 9;    c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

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

    static let tankID = UUID(uuidString: "11111111-0000-0000-0000-000000000001")!

    static func activeTank(completedAt: Date? = nil) -> Tank {
        Tank(
            id: tankID,
            startedAt: fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            decorPlacements: [],
            completedAt: completedAt
        )
    }

    static func completedTank() -> Tank {
        activeTank(completedAt: fixedNow)
    }

    static func galleryRecord(for tank: Tank) -> GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000009")!,
            tankID: tank.id,
            tankOrdinal: tank.tankOrdinal,
            creatureName: tank.companionName,
            species: tank.companionSpecies,
            theme: tank.companionSpecies.theme,
            journeyID: tank.journeyID,
            waterSegmentsPerBar: tank.waterSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? fixedNow,
            daysToComplete: 5,
            totalSteps: 50_000,
            // Frozen archival stat (the completed tank's lifetime water logs).
            totalWaterLogs: 15,
            seed: 1
        )
    }

    @MainActor
    static func store(
        currentTank: Tank?,
        waterLogCount: Int = 7,
        galleryRecords: [GalleryRecord] = [],
        reduceMotion: Bool = false
    ) -> StoreOf<TankFeature> {
        // Water lives in the lifetime log; seed it so the water bar renders at
        // `waterLogCount`/budget. Logs dated after the tank's start so they count
        // toward this tank via `computedWaterLogCount`.
        let start = currentTank?.startedAt ?? fixedNow
        let logs = (0..<waterLogCount).map { i in
            HydrationEntry(
                id: UUID(uuidString: "AA000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                loggedAt: start.addingTimeInterval(TimeInterval(i + 1) * 60)
            )
        }
        var state = TankFeature.State(
            currentTank: Shared(value: currentTank),
            lifetimeSteps: Shared(value: 40_000),
            hydrationLog: Shared(value: logs),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: galleryRecords),
            daysActive: Shared(value: Set([
                DayKey(year: 2026, month: 5, day: 8),
                DayKey(year: 2026, month: 5, day: 9),
                DayKey(year: 2026, month: 5, day: 10),
            ])),
            soundEnabled: Shared(value: false)
        )
        state.reduceMotion = reduceMotion
        return withDependencies {
            $0.date.now = fixedNow
            $0.continuousClock = ImmediateClock()
            $0.hydrationRepository  = InertHydrationRepository()
            $0.notificationsService = InertNotificationsService()
            $0.reviewPromptService  = InertReviewPromptService()
            $0.hapticsService       = InertHapticsService()
            $0.sharingService       = InertSharingService()
            $0.ambientAudioService  = InertAmbientAudioService()
            $0.soundEffectService   = InertSoundEffectService()
            $0.speciesRepository    = UnimplementedSpeciesRepository()
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = InertAnalyticsService()
        } operation: {
            Store(initialState: state) { TankFeature() }
        }
    }
}
#endif
