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
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotEmptyState(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                // reduceMotion: true freezes the CTA's attention pulse to a static
                // rim so the baseline is deterministic (the repeatForever breath
                // has no stable frame to capture offscreen).
                let view = EmptyStateView(onCreateTapped: {}, reduceMotion: true)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .snapshotGlassDisabled()
                    // The Still Water scene's ambient bubbles are a SpriteKit layer
                    // that doesn't render offscreen — drop it so the gradient-only
                    // backdrop captures deterministically.
                    .snapshotTankParticlesDisabled()
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: 600),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "empty-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// Active state — a first tank in progress: the full-bleed scene with the
    /// floating quick-stat pills, mood line, glass water + steps bars, and the
    /// Log-water CTA. The live SpriteKit scene is replaced by a static
    /// placeholder (Metal doesn't render through the snapshot path). The
    /// full-bleed layout has no intrinsic height, so it renders at a fixed
    /// device-sized canvas (iPhone 13 Pro / iPad Pro 12.9 portrait) with
    /// `minContentHeight` set to that height so the ZStack fills it.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveState(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let height: CGFloat = device.width > 500 ? 1366 : 844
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
                .frame(width: device.width)
                .background(.background)
                .snapshotLanguage(language)
                .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "active-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// Active state with no readable steps - the same screen plus the connect
    /// prompt under the steps bar.
    ///
    /// Worth its own baseline because the prompt is the one full-sentence string
    /// in the bars' fixed-width glass panel: it wraps to two lines in most
    /// locales and German's is half again as long as English's, so this is
    /// exactly the fixed-canvas case the language axis exists to catch.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateNoStepAccess(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(currentTank: tank, canReadSteps: false)
                let view = ActiveTankScreenContent(
                    store: store,
                    tank: tank,
                    now: Self.fixedNow,
                    minContentHeight: height
                ) {
                    ScenePlaceholder()
                }
                .frame(width: device.width)
                .background(.background)
                .snapshotLanguage(language)
                .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "active-no-steps-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// Completed state — matured creature, celebration header, glass stats grid,
    /// and the "Start a new tank" / share CTAs, full-bleed like the active
    /// screen. Rendered with `reduceMotion: true` so the header entrance is
    /// settled (deterministic) and the static scene placeholder stands in for
    /// the live scene. The full-bleed layout has no intrinsic height, so it
    /// renders at a fixed device-sized canvas.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotCompletedState(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let height: CGFloat = device.width > 500 ? 1366 : 844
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
                .frame(width: device.width)
                .background(.background)
                .snapshotLanguage(language)
                .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "completed-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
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
        reduceMotion: Bool = false,
        canReadSteps: Bool = true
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
        state.reduce(canReadSteps: canReadSteps)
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
            // The active/completed render resolves the tank's journey for the
            // simulation via `pushSimulationInputs` (runs after every action), so
            // this must be the live catalog — Unimplemented records a spurious
            // "should not be called" issue. Matches the reducer tests' setup; the
            // resolved journey only feeds the placeholder-rendered scene, so no
            // baseline changes.
            $0.journeyRepository    = BundledJourneyRepository()
            $0.analyticsService     = InertAnalyticsService()
        } operation: {
            Store(initialState: state) { TankFeature() }
        }
    }
}
#endif
