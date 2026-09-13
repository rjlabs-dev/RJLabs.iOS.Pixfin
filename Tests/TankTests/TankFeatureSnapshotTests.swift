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
                // With the Premium crown, which is what a user without a
                // subscription sees - and on this screen that is nearly everyone,
                // since it is reached before a first tank exists. A subscriber's
                // version drops the corner pill and changes nothing else, so it gets
                // no variant of its own; the visibility rule is a unit test, and the
                // active screen's `active-premium-*` already pins that the crown can
                // be absent.
                let view = EmptyStateView(
                    onCreateTapped: {},
                    onPremiumTapped: {},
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
    /// floating quick-stat pills, mood line, glass water + steps bars, and the
    /// Log-water CTA. The live SpriteKit scene is replaced by a static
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

    /// The subscriber's top row - the same active tank with the Premium crown
    /// gone, which is the only difference between the two renderings.
    ///
    /// It earns a variant of its own because the pill count changes the row's
    /// *arrangement*, not just its contents: five pills fit beside the creature's
    /// name on a phone where six do not, so this image and `active-` above pin
    /// the two branches of `topRow`'s `ViewThatFits` rather than two versions of
    /// one branch.
    ///
    /// English only. The question here is how many capsules are drawn and which
    /// branch that lands in, and the pills carry no text at all - a second
    /// language would render an identical row.
    @Test
    func snapshotActiveStatePremium() {
        let language = SnapshotLanguage.en
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(currentTank: tank, entitlement: .lifetime)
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
                    named: "active-premium-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The morph button, in both of the states it has: on a canonical creature,
    /// drawing the species' own hero, and on one wearing a morph, drawing that
    /// morph's hero. Either way it is the creature actually in the tank.
    ///
    /// A fixed 56pt circle now, so it cannot overflow the way the labelled
    /// capsule it replaced could - what the baseline pins is that it is there at
    /// all, that two circles balance the bottom row against the water FAB, and
    /// that the art differs between the two states, since the art is the only
    /// thing left saying which morph this is.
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

    /// Active state with the day's water allowance spent - the same screen plus
    /// the "today's water is in" notice directly under the water bar.
    ///
    /// Rendered as the whole screen rather than the row alone for the reason the
    /// steps notice is: the notice sits inside the bars' glass panel, so a locale
    /// whose copy takes an extra line grows that panel upward into the log button
    /// and the creature. This is the widest string the panel carries, and it
    /// interpolates a creature name on top, so it is the case most likely to
    /// overflow in the long locales.
    ///
    /// The bar behind it reads 4 / 15, not 12 / 15: the notice and the capped
    /// count are the same mechanism seen from two places, so a baseline showing
    /// the notice over an uncapped bar would mean the bar had stopped reading the
    /// credited count.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateDailyWaterCapReached(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank(dailyWaterLogCap: 4)
                // Eight logged today against a cap of four, so the allowance is
                // spent and four of the eight credited.
                let store = Self.store(currentTank: tank, waterLogCount: 0, waterLogsToday: 8)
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
                    named: "active-water-cap-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The ten seconds after a log: the quick-add button in its waiting state -
    /// grey fill, countdown ring on its edge - with the congratulation in the
    /// notice slot under the water bar.
    ///
    /// This state had no baseline at all through three rounds of device-found
    /// visual defects (a ring dimmed to invisibility by `.disabled`, an edge
    /// trace too thin to read, a fill that never reset), which is the argument
    /// for having one.
    ///
    /// What it can and cannot catch is worth stating. It pins the fill, the
    /// ring's presence and weight, the praise copy and the layout around them.
    /// It cannot catch the failure that actually shipped twice - a state stuck
    /// ON - because a still frame of a stuck button and a still frame of a
    /// working one are the same image. That belongs to the reducer tests, which
    /// assert the window closes.
    ///
    /// The praise takes the slot from the cap notice while it is up, so this
    /// renders on an uncapped tank to keep the two cases apart: the cap-notice
    /// baseline above is the standing state, this is the transient one.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateCoolingDown(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                // Position 3, so the copy is the variant that praises the habit
                // and claims no tank progress - the one a burst tapper sees.
                let store = Self.store(
                    currentTank: tank,
                    waterPraise: 3,
                    isCoolingDown: true
                )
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
                    named: "active-cooling-down-\(theme.label)-\(device.label)",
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
        dailyWaterLogCap: Int? = nil,
        completedAt: Date? = nil,
        variantID: String? = nil
    ) -> Tank {
        Tank(
            id: tankID,
            startedAt: fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            dailyWaterLogCap: dailyWaterLogCap,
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
        /// Extra logs dated on `fixedNow`'s own day, on top of `waterLogCount`
        /// (which lands on the tank's start day). The daily-cap notice keys off
        /// TODAY's logs, so it can't be produced by the default seed at all.
        waterLogsToday: Int = 0,
        galleryRecords: [GalleryRecord] = [],
        reduceMotion: Bool = false,
        canReadSteps: Bool = true,
        /// Colour morphs the tank's species offers. Empty by default, so every
        /// pre-existing baseline keeps the bottom row it was recorded with -
        /// the button has its own variant below.
        morphOffers: [CreatureVariant] = [],
        /// Today's log position a congratulation is owed to, and whether the
        /// quick-add button is inside its ten-second window. Both nil/false by
        /// default, so every pre-existing baseline keeps the ready button and
        /// the empty notice slot it was recorded with.
        waterPraise: Int? = nil,
        isCoolingDown: Bool = false,
        /// Drives the Premium crown pill, and it is the one parameter here whose
        /// default is NOT "keep the row the baselines were recorded with".
        ///
        /// `morphOffers` takes that approach one field up, and the reasoning does
        /// not transfer: a morph button is conditional on art a given species may
        /// never have, where the crown is on for everybody who has not paid - so
        /// hiding it by default would leave the app's single most common
        /// rendering unpinned. It is also the only one that changes the top row's
        /// *arrangement* rather than its contents: six pills push a phone off the
        /// single-row branch onto the grid, which is precisely the layout a
        /// baseline exists to catch.
        ///
        /// Value-backed either way rather than left to `State.init`'s
        /// `.iapEntitlements` default, which resolves the real persisted key -
        /// and a baseline whose pill count depends on what the recording machine
        /// has on disk is not a baseline.
        entitlement: Entitlement = .notSubscribed
    ) -> StoreOf<TankFeature> {
        // Water lives in the lifetime log; seed it so the water bar renders at
        // `waterLogCount`/budget. Logs dated after the tank's start so they count
        // toward this tank via `computedWaterLogCount`.
        let start = currentTank?.startedAt ?? fixedNow
        var logs = (0..<waterLogCount).map { i in
            HydrationEntry(
                id: UUID(uuidString: "AA000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                loggedAt: start.addingTimeInterval(TimeInterval(i + 1) * 60)
            )
        }
        logs += (0..<waterLogsToday).map { i in
            HydrationEntry(
                id: UUID(uuidString: "AB000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                // Minutes before `fixedNow`, so they land on its calendar day
                // whatever region records the baseline.
                loggedAt: fixedNow.addingTimeInterval(TimeInterval(-(i + 1)) * 60)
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
            // Injected rather than left to the production file-storage default, which
            // would render the reminders pill at 0 in every baseline - a count-bearing
            // pill drawn at its narrowest, which is the one width these images should
            // not be pinning.
            reminderSchedule: Shared(value: [
                HydrationReminder(hour: 8, minute: 0, isEnabled: true),
                HydrationReminder(hour: 12, minute: 30, isEnabled: true),
                HydrationReminder(hour: 18, minute: 0, isEnabled: false),
            ]),
            soundEnabled: Shared(value: false),
            entitlement: Shared(value: entitlement)
        )
        state.reduceMotion = reduceMotion
        // The returned effect is the prompt's impression; a snapshot has no store to run it.
        _ = state.reduce(canReadSteps: canReadSteps)
        state.morphOffers = morphOffers
        state.waterPraise = waterPraise
        // Deliberately in the PAST relative to the real clock a baseline is
        // recorded on, so `CooldownSchedule` yields one static frame at zero
        // progress: the ring renders as its bare track and the image is
        // reproducible. The waiting *state* - the grey fill, the swapped
        // accessibility label - reads off this being non-nil rather than off the
        // clock, which is exactly the split that image is here to pin.
        state.waterCooldownEndsAt = isCoolingDown ? fixedNow : nil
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
