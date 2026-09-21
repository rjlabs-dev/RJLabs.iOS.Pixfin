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
            for device in language.devices(for: theme) {
                // reduceMotion: true freezes the CTA's attention pulse to a static
                // rim so the baseline is deterministic (the repeatForever breath
                // has no stable frame to capture offscreen).
                // No corner pill: the Premium crown is retired with the hard
                // paywall, which removed every paywall entry point inside the app.
                let view = EmptyStateView(
                    onCreateTapped: {},
                    reduceMotion: true
                )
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
    /// floating quick-stat pills, the day-and-stage line and the glass steps
    /// bar. The live SpriteKit scene is replaced by a static
    /// placeholder (Metal doesn't render through the snapshot path). The
    /// full-bleed layout has no intrinsic height, so it renders at a fixed
    /// device-sized canvas (iPhone 13 Pro / iPad Pro 12.9 portrait) with
    /// `minContentHeight` set to that height so the ZStack fills it.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveState(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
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

    // `active-premium-*` is gone with the Premium crown. It existed because the
    // pill count changed the top row's *arrangement* - five pills fit beside the
    // creature's name on a phone where six did not - so a subscriber's row landed
    // in the other branch of `topRow`'s `ViewThatFits`. The crown is retired with
    // the hard paywall, so every user's row is the same four pills and `active-`
    // above is the only rendering there is.

    /// The morph button, in both of the states it has: on a canonical creature,
    /// drawing the species' own hero, and on one wearing a morph, drawing that
    /// morph's hero. Either way it is the creature actually in the tank.
    ///
    /// A fixed 56pt circle now, so it cannot overflow the way the labelled
    /// capsule it replaced could - what the baseline pins is that it is there at
    /// all, that it sits leading-aligned on its own row above the bar, and that
    /// the art differs between the two states, since the art is the only thing
    /// left saying which morph this is.
    ///
    /// The canonical state keeps its `offered` name from when the button drew
    /// the first variety on offer there instead; its baselines show the plain
    /// goldfish now.
    @Test(arguments: SnapshotLanguage.allCases, [nil, "shubunkin"] as [String?])
    func snapshotActiveStateMorphButton(language: SnapshotLanguage, variantID: String?) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank(variantID: variantID)
                let store = Self.store(currentTank: tank, morphOffers: Self.goldfishMorphs)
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
                    named: "morph-button-\(variantID ?? "offered")-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// Active state with no readable steps - the same screen plus the connect
    /// prompt under the steps bar.
    ///
    /// Covers the prompt's PLACEMENT in the bars panel. The copy variant is taken
    /// from this test's own device axis, so an iPhone baseline shows the iPhone
    /// copy and an iPad baseline the iPad one - what each device really renders.
    /// It must not be read from `UIDevice`: that would make every baseline depend
    /// on which simulator happened to record it.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateNoStepAccess(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(currentTank: tank, canReadSteps: false)
                let view = ActiveTankScreenContent(
                    store: store,
                    tank: tank,
                    now: Self.fixedNow,
                    minContentHeight: height,
                    forcedIsPad: device == .iPad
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

    /// The iPad copy at iPhone width - the one pairing the test above cannot
    /// reach, since it renders each copy only at its own device's width.
    ///
    /// It is reachable in the app: `UIRequiresFullScreen` is unset and all four
    /// iPad orientations are declared, so Slide Over and Split View put a `.pad`
    /// device at roughly iPhone width. That pairs the longest string in the
    /// catalog with the narrowest canvas it can land on, and the risk is not just
    /// ugly wrapping - the notice sits inside the bars' glass panel, so enough
    /// extra lines grow the panel into the creature and the log button above it.
    /// Rendering the whole screen rather than the row alone is what catches that.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateNoStepAccessNarrowPad(language: SnapshotLanguage) {
        for theme in language.themes {
            let width = DeviceConfig.iPhone.width
            let tank = Self.activeTank()
            let store = Self.store(currentTank: tank, canReadSteps: false)
            let view = ActiveTankScreenContent(
                store: store,
                tank: tank,
                now: Self.fixedNow,
                minContentHeight: 844,
                forcedIsPad: true
            ) {
                ScenePlaceholder()
            }
            .frame(width: width)
            .background(.background)
            .snapshotLanguage(language)
            .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: width, height: 844),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "active-no-steps-narrow-pad-\(theme.label)",
                language: language
            )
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
            for device in language.devices(for: theme) {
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

    static let goldfishMorphs = [
        CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
        CreatureVariant(id: "sarasa", speciesID: "goldfish"),
    ]

    static func activeTank(
        completedAt: Date? = nil,
        variantID: String? = nil
    ) -> Tank {
        Tank(
            id: tankID,
            startedAt: fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            decorPlacements: [],
            completedAt: completedAt,
            variantID: variantID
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
            growthSegmentsPerBar: tank.growthSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? fixedNow,
            daysToComplete: 5,
            totalSteps: 50_000,
            seed: 1
        )
    }

    @MainActor
    static func store(
        currentTank: Tank?,
        galleryRecords: [GalleryRecord] = [],
        reduceMotion: Bool = false,
        canReadSteps: Bool = true,
        /// Colour morphs the tank's species offers. Empty by default, so every
        /// pre-existing baseline keeps the bottom row it was recorded with -
        /// the button has its own variant below.
        morphOffers: [CreatureVariant] = [],
        /// Nothing on these screens is drawn differently by tier any more - the
        /// Premium crown was the last thing that was, and it is retired with the
        /// hard paywall. Kept as a parameter so a future tier-dependent rendering
        /// has somewhere to be pinned from.
        ///
        /// Value-backed rather than left to `State.init`'s `.iapEntitlements`
        /// default, which resolves the real persisted key - a baseline that
        /// depends on what the recording machine has on disk is not a baseline.
        entitlement: Entitlement = .notSubscribed
    ) -> StoreOf<TankFeature> {
        var state = TankFeature.State(
            currentTank: Shared(value: currentTank),
            lifetimeSteps: Shared(value: 40_000),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: galleryRecords),
            daysActive: Shared(value: Set([
                DayKey(year: 2026, month: 5, day: 8),
                DayKey(year: 2026, month: 5, day: 9),
                DayKey(year: 2026, month: 5, day: 10),
            ])),
            // Injected rather than left to the production file-storage default, which
            // would draw the reminders pill with no count in every baseline - zero is
            // left off, so the pill is the bell alone - and the count-bearing capsule is
            // the shape these images should be pinning.
            reminderSchedule: Shared(value: [
                WaterReminder(hour: 8, minute: 0, isEnabled: true),
                WaterReminder(hour: 12, minute: 30, isEnabled: true),
                WaterReminder(hour: 18, minute: 0, isEnabled: false),
            ]),
            soundEnabled: Shared(value: false),
            entitlement: Shared(value: entitlement)
        )
        state.reduceMotion = reduceMotion
        // The returned effect is the prompt's impression; a snapshot has no store to run it.
        _ = state.reduce(canReadSteps: canReadSteps)
        state.morphOffers = morphOffers
        return withDependencies {
            $0.date.now = fixedNow
            $0.continuousClock = ImmediateClock()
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
