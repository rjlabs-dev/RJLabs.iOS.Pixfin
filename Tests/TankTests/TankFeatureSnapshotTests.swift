#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import Diver
import Models
import Progression
import SharedUI
import SnapshotTesting
import Sharing
import SwiftUI
import TankBackground
import Testing
import UIKit

@testable import Tank

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankFeatureSnapshotTests {

    @Test(arguments: SkyCondition.allCases, TankForecast.Daylight.allCases)
    func snapshotWeatherSky(condition: SkyCondition, daylight: TankForecast.Daylight) {
        for theme in Theme.allCases {
            for device in DeviceConfig.allCases {
                let height: CGFloat = device == .iPad ? 1366 : 844
                let tank = Self.activeTank()
                let forecast = MockWeatherService.forecast(condition: condition, daylight: daylight, now: Self.fixedNow)
                let store = Self.store(currentTank: tank, reduceMotion: true,
                                       availableMorphs: Self.goldfishMorphs, forecast: forecast)
                let view = ActiveTankScreenContent(store: store, tank: tank, now: Self.fixedNow,
                                                  minContentHeight: height) {
                    GeometryReader { geometry in
                        ZStack(alignment: .top) {
                            TankBackgroundView(journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                                               reduceMotion: true)
                                .overlay {
                                    if condition == .clear || condition == .partlyCloudy { WeatherSunRays() }
                                    if WeatherPrecipitation.falls(condition) {
                                        WeatherWaterPrecipitation(condition: condition, reduceMotion: true, isActive: false)
                                    }
                                }
                                .frame(height: geometry.size.height - WeatherSkyBand.waterTop)
                                .clipped()
                                .offset(y: WeatherSkyBand.waterTop)
                            WeatherSkyBand(forecast: forecast, reduceMotion: true, isActive: false)
                                .frame(height: WeatherSkyBand.height)
                        }
                    }
                }
                .frame(width: device.width)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)
                .snapshotGlassDisabled()
                .snapshotTankParticlesDisabled()
                assertSnapshot(of: view,
                    as: .image(layout: .fixed(width: device.width, height: height),
                               traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                    named: "sky-\(condition.rawValue)-\(daylight.rawValue)-\(theme.label)-\(device.label)")
            }
        }
    }

    /// A failed fetch: the sky layout kept, a neutral sky, and "Weather unavailable" in the
    /// readout's place - or "Updating…" while a tap on it is being answered.
    @Test(arguments: SnapshotLanguage.allCases, [false, true])
    func snapshotWeatherUnavailable(language: SnapshotLanguage, updating: Bool) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device == .iPad ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(currentTank: tank, reduceMotion: true, availableMorphs: Self.goldfishMorphs,
                                       weatherUnavailable: true, retryingWeather: updating)
                let view = ActiveTankScreenContent(store: store, tank: tank, now: Self.fixedNow,
                                                  minContentHeight: height) {
                    GeometryReader { geometry in
                        ZStack(alignment: .top) {
                            TankBackgroundView(journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                                               reduceMotion: true)
                                .frame(height: geometry.size.height - WeatherSkyBand.waterTop)
                                .clipped()
                                .offset(y: WeatherSkyBand.waterTop)
                            WeatherSkyBand(forecast: nil, reduceMotion: true, isActive: false)
                                .frame(height: WeatherSkyBand.height)
                        }
                    }
                }
                .frame(width: device.width)
                .snapshotLanguage(language)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)
                .snapshotGlassDisabled()
                .snapshotTankParticlesDisabled()
                assertSnapshot(of: view,
                    as: .image(layout: .fixed(width: device.width, height: height),
                               traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                    named: "sky-unavailable\(updating ? "-updating" : "")-\(theme.label)-\(device.label)",
                    language: language)
            }
        }
    }

    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotForecast(language: SnapshotLanguage) {
        let forecast = MockWeatherService.forecast(condition: .rain, daylight: .day, now: Self.fixedNow)
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let host = UIHostingController(rootView: TankForecastSheet(forecast: forecast, onClose: {})
                    .snapshotLanguage(language).preferredColorScheme(theme.colorScheme).snapshotGlassDisabled())
                assertSnapshot(of: host, as: .image(on: device.config,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                    named: "forecast-\(theme.label)-\(device.label)", language: language)
            }
        }
    }

    // The empty state had a baseline here (`snapshotEmptyState`, named
    // `empty-<theme>-<device>`). Both it and `EmptyStateView` are gone: the Home
    // tab's navigation root is the new-tank flow's theme step whenever there is
    // no tank, so what that surface looked like is now
    // `ThemePickerFeatureSnapshotTests`' business. **Its 9 baseline PNGs are
    // orphaned and want pruning by hand** - they are still on disk under
    // `__Snapshots__/TankFeatureSnapshotTests/*/snapshotEmptyState-*.png`.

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
    /// all, that it sits trailing-aligned on its own row above the bar, and that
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
                let store = Self.store(currentTank: tank, availableMorphs: Self.goldfishMorphs)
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
                    named: "morph-button-\(variantID ?? "canonical")-\(theme.label)-\(device.label)",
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

    /// Today's walk under the steps bar, in both of its states: under way, with the time
    /// left, and met, with the check. No projection line under them: it was dropped to give the
    /// diving buddy's lines room.
    ///
    /// What the baselines pin is the fit. The count and the time left share one line where
    /// they fit and stack where they do not, and the longest time-left strings ("noch etwa
    /// 20 Min.", "environ 20 min restantes") beside a grouped count are exactly the pair
    /// that decides which - on the narrowest canvas, in the glass panel the bar sits in,
    /// where every extra line grows the panel into the creature.
    @Test(arguments: SnapshotLanguage.allCases, [false, true])
    func snapshotActiveStateDailyWalk(language: SnapshotLanguage, met: Bool) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(
                    currentTank: tank,
                    lifetimeSteps: met ? 26_000 : 20_000,
                    dailyWalk: DailyWalk(
                        day: DayKey(Self.fixedNow),
                        steps: met ? 5_200 : 2_900,
                        goal: 4_800
                    )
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
                    named: "daily-walk-\(met ? "met" : "under-way")-\(theme.label)-\(device.label)",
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

// MARK: - The diving buddy's visits

extension TankFeatureSnapshotTests {

    /// A visit on screen for `moment`, in place and talking, saying the line a buddy that has
    /// said nothing yet would pick for it. Picked rather than written out, since a pooled line
    /// can only come from the picker; the seed fixes which. The widget offer's line is its own,
    /// with its two buttons under it.
    static func diverVisit(_ moment: TankFeature.DiverVisit.Moment) -> TankFeature.DiverVisit {
        let lineMoment: DiverMoment
        switch moment {
        case .hello: lineMoment = .hello
        case .goalMet: lineMoment = .goalMet
        case .stageUp: lineMoment = .stageUp
        case .completed: lineMoment = .completed
        case .tapped: lineMoment = .tapped
        case .widgetSuggestion:
            return TankFeature.DiverVisit(
                id: 1,
                tankID: tankID,
                moment: moment,
                line: .widgetSuggestion(name: "Goldie"),
                phase: .talking,
                isDepartureScheduled: false
            )
        }
        let pick = DiverLinePicker.pick(
            lineMoment,
            context: DiverLineContext(name: "Goldie", stageName: "Fry", stepsToday: 5_200, daysTogether: 5),
            history: .fresh,
            today: DayKey(fixedNow),
            seed: 7
        )
        return TankFeature.DiverVisit(
            id: 1,
            tankID: tankID,
            moment: moment,
            line: pick.line,
            phase: .talking,
            isDepartureScheduled: moment != .completed
        )
    }

    /// The diving buddy visiting the running tank, for each moment it visits one for: the
    /// day's hello (waving), a met goal (the high five's raised hand), a stage-up (amazed) and
    /// the widget offer (waving, "Show me how" and "Not now" under its line).
    /// It peeks over the steps panel at the trailing side, the panel's top edge cropping it
    /// above the shoulders, its line beside it; the name row, the pills and the panel are
    /// untouched. Drawn in place and still, its line whole, as the creature-scene switch has it.
    @Test(arguments: SnapshotLanguage.allCases, [
        TankFeature.DiverVisit.Moment.hello, .goalMet, .stageUp, .widgetSuggestion,
    ])
    func snapshotActiveStateDiverVisit(language: SnapshotLanguage, moment: TankFeature.DiverVisit.Moment) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(currentTank: tank, diverVisit: Self.diverVisit(moment))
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
                .snapshotCreatureScenesDisabled()
                .snapshotTankParticlesDisabled()

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "active-diver-\(moment.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The hello beside the morph button, which keeps its place at the panel's trailing end:
    /// the buddy stands on the panel to its leading side.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateDiverVisitBesideMorphButton(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let store = Self.store(
                    currentTank: tank,
                    availableMorphs: Self.goldfishMorphs,
                    diverVisit: Self.diverVisit(.hello)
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
                .snapshotCreatureScenesDisabled()
                .snapshotTankParticlesDisabled()

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "active-diver-morph-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The hello under the weather sky, where the name row sits on the panel: the row fades out
    /// for the visit (keeping its place) and the buddy stands on the panel, its line taking the
    /// row's room.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActiveStateDiverVisitUnderTheSky(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.activeTank()
                let forecast = MockWeatherService.forecast(condition: .clear, daylight: .day, now: Self.fixedNow)
                let store = Self.store(
                    currentTank: tank,
                    reduceMotion: true,
                    forecast: forecast,
                    diverVisit: Self.diverVisit(.hello)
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
                .snapshotCreatureScenesDisabled()
                .snapshotTankParticlesDisabled()

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "active-diver-sky-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The completed tank with its buddy, both arms up, cheering, peeking over the stats card
    /// and staying, its line beside it; the header, the pills, the stats and the CTA untouched.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotCompletedStateDiverVisit(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let height: CGFloat = device.width > 500 ? 1366 : 844
                let tank = Self.completedTank()
                let store = Self.store(
                    currentTank: tank,
                    galleryRecords: [Self.galleryRecord(for: tank)],
                    reduceMotion: true,
                    diverVisit: Self.diverVisit(.completed)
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
                .snapshotCreatureScenesDisabled()
                .snapshotTankParticlesDisabled()

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .fixed(width: device.width, height: height),
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "completed-diver-\(theme.label)-\(device.label)",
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
        availableMorphs: [CreatureVariant] = [],
        /// Nothing on these screens is drawn differently by tier any more - the
        /// Premium crown was the last thing that was, and it is retired with the
        /// hard paywall. Kept as a parameter so a future tier-dependent rendering
        /// has somewhere to be pinned from.
        ///
        /// Value-backed rather than left to `State.init`'s `.iapEntitlements`
        /// default, which resolves the real persisted key - a baseline that
        /// depends on what the recording machine has on disk is not a baseline.
        entitlement: Entitlement = .notSubscribed,
        /// The tank's live count. A full first tank by default, which is what every
        /// pre-existing baseline was recorded against; today's walk passes a count part way
        /// up the bar, since a full bar has no next stage to project.
        lifetimeSteps: Int = 40_000,
        /// Today's walk under the bar. `nil` by default, so every pre-existing baseline keeps
        /// the bars panel it was recorded with - the line has its own variant.
        dailyWalk: DailyWalk? = nil,
        forecast: TankForecast? = nil,
        /// A failed fetch: the sky layout with a neutral sky and the retry button.
        weatherUnavailable: Bool = false,
        /// A tap on that button being answered, drawn as "Updating…".
        retryingWeather: Bool = false,
        /// The diving buddy's visit on screen. `nil` by default, so every pre-existing baseline
        /// keeps the screen it was recorded with - the visits have their own cases.
        diverVisit: TankFeature.DiverVisit? = nil
    ) -> StoreOf<TankFeature> {
        var state = TankFeature.State(
            currentTank: Shared(value: currentTank),
            lifetimeSteps: Shared(value: lifetimeSteps),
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
                WalkReminder(hour: 8, minute: 0, isEnabled: true),
                WalkReminder(hour: 12, minute: 30, isEnabled: true),
                WalkReminder(hour: 18, minute: 0, isEnabled: false),
            ]),
            soundEnabled: Shared(value: false),
            entitlement: Shared(value: entitlement),
            // Value-backed, like the entitlement: the walk is a persisted slice, and every
            // case of a parameterized test would otherwise share one reference to it.
            dailyWalk: Shared(value: dailyWalk),
            // Value-backed, like the walk: both are persisted slices, and a baseline that
            // depends on what the recording machine has on disk is not a baseline.
            diverLineHistory: Shared(value: .fresh),
            diverHelloDay: Shared(value: 0)
        )
        state.forecast = forecast
        state.diverVisit = diverVisit
        state.weatherUnavailable = weatherUnavailable
        state.isRetryingWeather = retryingWeather
        state.locationAuthorization = forecast == nil && !weatherUnavailable ? .notDetermined : .allowed
        state.reduceMotion = reduceMotion
        // The returned effect is the prompt's impression; a snapshot has no store to run it.
        _ = state.reduce(canReadSteps: canReadSteps)
        state.availableMorphs = availableMorphs
        return withDependencies {
            $0.locationService = InertLocationService()
            $0.weatherService = InertWeatherService()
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
