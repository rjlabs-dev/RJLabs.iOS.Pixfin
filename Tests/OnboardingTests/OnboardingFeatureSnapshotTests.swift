#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureCarousel
import Models
import Progression
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingFeatureSnapshotTests {

    @Test(arguments: OnboardingFeature.Step.allCases, SnapshotLanguage.allCases)
    func snapshot(step: OnboardingFeature.Step, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.healthKitService = InertHealthKitService()
                    $0.analyticsService = InertAnalyticsService()
                    // Page one's view starts its wheel turning on a clock. Never advanced, so
                    // the phone stays on its first slide for the capture.
                    $0.continuousClock = TestClock()
                } operation: {
                    Store(
                        initialState: Self.opening(step),
                        reducer: { OnboardingFeature() }
                    )
                }
                // `reduceMotion: true` stills the water backdrop - its particles and
                // parallax have no stable offscreen frame. `accessibilityReduceMotion`
                // is read-only, so the suite renders the content view directly rather
                // than `OnboardingView` and passes the flag as a value. (It used to
                // freeze the CTAs' attention pulse as well; that pulse is gone from
                // this flow.)
                // `forcedDevice` so the iPad capture draws page one's iPad and the plan page's
                // iPad wording rather than whatever idiom the simulator running the suite has,
                // and `forcedToday` so the day the plan page names, and the days on page one's
                // device, are the same whatever day a baseline is recorded on.
                // `displayScale` pinned to the device the axis models, because the
                // companion page's carousel rounds its tanks to whole device pixels, and
                // the naming page draws its creature at the size it has in one, so an
                // unpinned one would lay them out differently on a 3x host than a 2x one.
                // No other page reads it.
                // The seven question pages draw the companion's disc at the end of the top
                // band, since each opens on a companion kept, and every page with the chrome
                // keeps the disc's room beside its progress bar. The disc is at rest: it hops
                // only when an answer changes, which a snapshot never sends.
                let host = UIHostingController(
                    rootView: OnboardingScreenContent(
                        store: store,
                        reduceMotion: true,
                        forcedDevice: device.mockupDevice,
                        forcedToday: step == .reminders ? RemindersVariant.today : PlanVariant.today
                    )
                        .snapshotLanguage(language)
                        .environment(\.displayScale, device.displayScale)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(step.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The non-default Health states: connected and blocked each show a status and Continue.
    /// A failed request shows an alert over the Health page. Inert services keep `.onLoad`'s
    /// probe suspended, so the seeded permission state drives the view. No name is
    /// kept, so the page draws its no-name copy, "Connect Health", over Still Water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotPermissionStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in PermissionVariant.allCases {
                    var state = OnboardingFeature.State(startingOn: variant.step)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .modifier(SnapshotAlertOverlay(
                                showing: variant.showsErrorAlert,
                                title: OnboardingFeature.errorTitle,
                                message: OnboardingFeature.healthKitErrorMessage
                            ))
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// Page one's other states: the phone's other two slides and Skip ahead for a recognized
    /// subscriber. Reduce Motion draws the phone upright, as a reader with it on sees it.
    /// The phone's screens are dated from `PlanVariant.today`, as the step-by-step test's are,
    /// so the plan's dates and the companion's do not change with the day a baseline is recorded.
    /// The iPad capture pins the device to an iPad, so its slides are the drawn iPad's: the tab bar
    /// across the top, the Progress tab from Goals met down, and the Gallery from its header.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotConceptStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in ConceptVariant.allCases {
                    var state = OnboardingFeature.State(startingOn: .concept)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                        // Never advanced, so the wheel stays on the slide the variant seats.
                        $0.continuousClock = TestClock()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(
                            store: store,
                            reduceMotion: true,
                            forcedDevice: device.mockupDevice,
                            forcedToday: PlanVariant.today
                        )
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The companion page with a creature chosen: its tank's ring and check, the creature on
    /// the Continue button, which is enabled now, and the creature's own water behind the page,
    /// which follows the tap. The step-by-step test above draws the page as it opens, with
    /// nothing chosen, Continue dimmed and Still Water behind it. The row is at rest under the
    /// suite's Reduce Motion, so the giant squid's tank opens the loop in view.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotCompanionStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in CompanionVariant.allCases {
                    var state = OnboardingFeature.State(startingOn: .companion)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .environment(\.displayScale, device.displayScale)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The naming page with a name of the reader's own, as long as a name may be: the field
    /// wrapped to a second line, the counter at the cap in its heavier weight, and the creature
    /// and the field re-centred as one block around the taller field. The step-by-step test above
    /// draws the page as it opens, its field holding the creature's suggested name.
    /// Both draw the creature at rest, out of its tank.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotNamingStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in NamingVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .naming)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .environment(\.displayScale, device.displayScale)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The meet page's other states: a name as long as a name may be, over a creature whose
    /// first stage is a thin larva - the tallest copy under the flattest creature - and the
    /// copy the page says when no name was kept, both with the bar at rest; and the bar dragged
    /// half way and to the end, the jellyfish drawn at the stage each reaches and named under the
    /// bar. The step-by-step test draws the page as the tour opens it, on the jellyfish's first
    /// stage over the empty bar. The creature is drawn at rest in every one, so each shows its
    /// stage rather than a stage-up on its way to it.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotMeetStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in MeetVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .meet)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .environment(\.displayScale, device.displayScale)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The diving buddy's page's other states: a name as long as a name may be, which the
    /// diver's greeting and the sentence under it both carry - the longest copy the page says, the
    /// line wrapping beside the diver on the smallest devices - over the clownfish's water; and no
    /// name kept, which draws the diver waving with no line and the sentence's no-name copy. The
    /// step-by-step test draws the page as the tour opens it, the diver greeting "Pip" in the
    /// jellyfish's water. The diver is drawn in place with its line whole in every one: the
    /// creature scenes' switch is off, which stops its entrance, its reveal and its idle motion.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotDiverStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in DiverVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .diver)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .environment(\.displayScale, device.displayScale)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The goal page's other state: two goals ticked, and Continue lit, over the poison
    /// frog's flooded forest, which is bright in Light mode - so the title and the line
    /// under it take the dark ink there. The step-by-step test draws the page as it opens,
    /// with nothing ticked and Continue dimmed, over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotGoalStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in GoalVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .goal)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The activity page's other state: an answer chosen, and Continue lit, over the betta's
    /// Quiet Pond, which is pale in Light mode - so the captions under the rows take the dark
    /// ink there, the page's one line of small text over bright water. The step-by-step test
    /// draws the page as it opens, with nothing chosen and Continue dimmed, over the
    /// jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotActivityStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in ActivityVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .activity)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The obstacles page's other state: two obstacles ticked, and Continue lit, over the river
    /// dolphin's Night Lilies, a violet night deepening to magenta - so the ticked rows' accent
    /// strokes and checks sit on water no other question page's baseline draws them on. The
    /// step-by-step test draws the page as it opens, with nothing ticked and Continue dimmed,
    /// over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotObstaclesStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in ObstaclesVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .obstacles)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The how-it-helps page's other states: every obstacle kept under a name at the cap - six
    /// cards under the longest title, more than any phone shows at once, so the capture is the
    /// page as it arrives, the last cards below the pinned bar - over the clownfish's Tropical
    /// Reef Swim, which is bright in Light mode, where the title takes the dark ink; and the
    /// copy the page says with no name kept. The step-by-step test draws the page as it opens
    /// on two obstacles, over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotHowItHelpsStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in HowItHelpsVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .howItHelps)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The other-apps page's other state: "No, Pixfin is my first" chosen, and Continue lit,
    /// over the pond turtle's Petal Raft, pink water no other question page's baseline draws,
    /// which is bright in Light mode - so the title takes the dark ink there. The longer of the
    /// two rows is the one chosen, since it is the one that runs to two lines on a small phone
    /// in some languages. The step-by-step test draws the page as it opens, with nothing chosen
    /// and Continue dimmed, over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotOtherAppsStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in OtherAppsVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .otherApps)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The other-apps-reason page's other state: the streak row chosen, and Continue lit, over
    /// the giant salamander's Maple Fall, warm persimmon water no other question page's baseline
    /// draws, which is bright in Light mode - so the title takes the dark ink there. The streak
    /// row is the one chosen because it runs to two lines on a small phone in most languages. The
    /// step-by-step test draws the page as it opens, with nothing chosen and Continue dimmed,
    /// over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotOtherAppsReasonStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in OtherAppsReasonVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .otherAppsReason)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The different page's other states: a no, which leads with the page's first three and sets
    /// none apart, under no name - so both lines that say the name are drawn in their "your
    /// companion" form - over the koi's Dragon Gate, bright in Light mode; effort, a reason
    /// outside the first three and so drawn only when the reader gave it, under a name at the
    /// cap, over the piranha's near-black Blackwater Night; and boredom, the other reason outside
    /// the first three, over the freshwater crab's near-greyscale Snow Viewing, bright in Light
    /// mode. With the opening variant, every line the page can say is drawn once. The
    /// step-by-step test draws the page as it opens after a yes and the streak, over the
    /// jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotDifferentStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in DifferentVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .different)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The source page's other state: "Searching the App Store" chosen, and Continue lit, over the
    /// blacktip reef shark's Sunset Reef, warm gold dusk water no other question page's baseline
    /// draws, which is bright in Light mode - so the title takes the dark ink there. That row is
    /// the one chosen because it is the page's longest, two lines on a small phone in Spanish,
    /// French and Portuguese, where a no-break space keeps "App Store" on one of them. The
    /// step-by-step test draws the page as it opens, with nothing chosen and Continue dimmed, over
    /// the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotSourceStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in SourceVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .source)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The placement page's other states: the Apple Watch's row drawn for a paired watch, with the
    /// Home Screen and the watch ticked under a name at the 32-character cap - the longest title
    /// the page can have, and four rows under the tile - over the electric eel's River Storm,
    /// bright in Light mode; and "Just in the app" ticked alone with no name kept, so the title
    /// says "your companion" and the tile the species' own name, over the sea pig's cold Marine
    /// Snow. The step-by-step
    /// test draws the page as it opens, with no watch paired, nothing ticked and Continue dimmed,
    /// over the jellyfish's dark water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotPlacementStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in PlacementVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .placement)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The Health page's other state worth a baseline: a name at the 32-character cap - the
    /// longest title and line the page can have - with the blocked state's status and Continue,
    /// over the goldfish's Freshwater Drift, bright in Light mode. On the smallest phone the
    /// page's copy can outgrow the room that
    /// bar leaves, and then it scrolls. The step-by-step test draws the page as the tour opens
    /// it, under "Pip" in the jellyfish's water, and the permission states its no-name copy.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotHealthKitStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in HealthKitVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .healthKit)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The page as the tour opens it. The naming page is only ever reached with a companion
    /// chosen and kept, the meet page with a name kept as well, the diving buddy's page with the
    /// same companion and name, the goal, activity and
    /// obstacles pages after both, the how-it-helps and other-apps pages with obstacles kept
    /// too, the other-apps-reason page with a yes kept as well, the different, source and
    /// placement pages with a reason kept after the yes, the Health page with a place kept
    /// after those, the walk-time page with Health answered as well, the reminders page with a
    /// time kept on top, the loader with the reminder set, and the plan page after all of it
    /// with a week of steps read, so the step-by-step test opens each on them, in that
    /// creature's water. The loader is drawn part of the way through, which shows each of its
    /// rows' marks at once. The commit page opens on the jellyfish kept under "Pip", grown up with
    /// no tank round it and its hold not begun, as the plan page's Continue leaves it.
    private static func opening(_ step: OnboardingFeature.Step) -> OnboardingFeature.State {
        var state = OnboardingFeature.State(startingOn: step)
        if step == .naming { NamingVariant.opening.apply(to: &state) }
        if step == .meet { MeetVariant.opening.apply(to: &state) }
        if step == .diver { DiverVariant.opening.apply(to: &state) }
        if step == .goal { GoalVariant.opening.apply(to: &state) }
        if step == .activity { ActivityVariant.opening.apply(to: &state) }
        if step == .obstacles { ObstaclesVariant.opening.apply(to: &state) }
        if step == .howItHelps { HowItHelpsVariant.opening.apply(to: &state) }
        if step == .otherApps { OtherAppsVariant.opening.apply(to: &state) }
        if step == .otherAppsReason { OtherAppsReasonVariant.opening.apply(to: &state) }
        if step == .different { DifferentVariant.opening.apply(to: &state) }
        if step == .source { SourceVariant.opening.apply(to: &state) }
        if step == .placement { PlacementVariant.opening.apply(to: &state) }
        if step == .healthKit { HealthKitVariant.opening.apply(to: &state) }
        if step == .walkTime { WalkTimeVariant.opening.apply(to: &state) }
        if step == .weather { WeatherVariant.opening.apply(to: &state) }
        if step == .reminders { RemindersVariant.opening.apply(to: &state) }
        if step == .building { BuildingVariant.opening.apply(to: &state) }
        if step == .plan { PlanVariant.opening.apply(to: &state) }
        if step == .commit { CommitVariant.opening.apply(to: &state) }
        return state
    }

    /// The walk-time page's other states: the lunch row chosen, its picker in the caption's place
    /// set to a time the reader moved it to, under a name at the 32-character cap - the longest
    /// line under the title the page can have - over the genji firefly's Firefly Dusk, which no
    /// other onboarding baseline draws; and "It changes day to day" chosen with no name kept, so
    /// the line under the title says "We'll nudge you then." and no row draws a picker, over the
    /// viperfish's Deep Sea Descent. The English baselines draw every time in the 12-hour clock
    /// and the rest in the 24-hour one. The step-by-step test draws the page as it opens, nothing
    /// chosen and Continue dimmed, under "Pip" in the jellyfish's water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotWalkTimeStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in WalkTimeVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .walkTime)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The weather page's other states: location declined, under a name at the 32-character cap -
    /// the longest title the page can have - so the declined words with Open Settings and Not now
    /// stand in for Continue, and the line under the title without the weather obstacle, over the
    /// octopus's Moonlit Reef; and no name kept after "It changes day to day", so the title says
    /// "Know when it's dry" and the sky carries no time, over the seahorse's Tropical Reef Swim,
    /// bright in Light. The step-by-step test draws the page as it opens, never asked, under "Pip"
    /// in the jellyfish's water, the line led by the weather obstacle and 12:30 PM in the sky.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotWeatherStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in WeatherVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .weather)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.locationService = InertLocationService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The reminders page's other states: declined before the page, under a name at the
    /// 32-character cap - the longest title the page can have - so the reminders sheet's words for
    /// the state and Open Settings and Not now stand in for Continue, over the octopus's Moonlit
    /// Reef, which no other onboarding baseline draws; and no name kept, so the title says "We'll
    /// remind you at 7:45 PM", over the seahorse's Tropical Reef Swim, bright in Light. The English
    /// baselines draw the time in the 12-hour clock and the rest in the 24-hour one. The
    /// step-by-step test draws the page as it opens, never asked, under "Pip" in the jellyfish's
    /// water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotRemindersStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in RemindersVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .reminders)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true, forcedToday: RemindersVariant.today)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The loader's other states: every row ticked and the bar at 100%, under a name at the
    /// 32-character cap - the longest title and tank row the page can have - with the reminder at
    /// 7:45 PM, over the blue tang's Sunset Reef, bright in Light; the same ready state under
    /// "Pip" in the jellyfish's water, both with the diving buddy in the bottom trailing corner
    /// under the checklist, its line drawn whole, smaller where the room there is short and never
    /// over the checklist; and the page's first frame, at
    /// 0% with nothing begun, after Health declined and "It changes day to day" with no name kept,
    /// so its three rows are the ones with nothing to read and no reminder, over the arapaima's
    /// Blackwater Night. The English baselines draw the time in the 12-hour clock and the rest in
    /// the 24-hour one. The step-by-step test draws the page part of the way through, under "Pip"
    /// in the jellyfish's water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotBuildingStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in BuildingVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .building)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                            .snapshotGlassDisabled()
                            .snapshotTankParticlesDisabled()
                            .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The plan page's other states. No steps at all: the plan a sitting reader's answers set,
    /// with the steps notice and Continue, using the iPad wording on the iPad, over the
    /// rosy bitterling's Snow Viewing, bright in Light. The Settings replay of an install whose
    /// tour never asked, with no tank running: a week that plans past 8,000 a day, so "Already past
    /// the target" over the plan's scale, "Your plan: 10,300" pointed at past "Target: 8,000", the
    /// companion unnamed and undrawn, and the answers card saying only what the plan is built on,
    /// over Still Water. A week so short the days would pass two weeks: the encouragement in their
    /// place, under a name at the 32-character cap - the longest line the companion's card can
    /// have - over the silver arowana's Night Lilies. And
    /// too little of a week: the plan an "on my feet" reader's answers set, every goal ticked, a
    /// reminder at 7:45 PM and "How we set it" open, drawn scrolled to its end - the cards a phone
    /// shows only after scrolling - over the medaka's Maple Fall. The English baselines draw the
    /// time in the 12-hour clock and the rest in the 24-hour one. The step-by-step test draws the
    /// page as most readers meet it, a week of steps under "Pip" in the jellyfish's water.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotPlanStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in PlanVariant.allCases where variant != .opening {
                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                        $0.date = .constant(PlanVariant.today)
                    } operation: {
                        Store(initialState: variant.state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(
                            store: store,
                            reduceMotion: true,
                            forcedDevice: device.mockupDevice,
                            forcedToday: PlanVariant.today,
                            forcedPlanScrollAnchor: variant.scrollAnchor
                        )
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

    /// The commit page's other states, the hold pinned through the shell's `forcedFillFraction`
    /// rather than caught wherever a hold had got it to: held half way, the ring round the hold
    /// button half full and Pixfin, arms up and amazed, saying "Look at Pip go! Don't let go.";
    /// complete, Pixfin cheering "Pip loves walking with you! Your first walk starts today.", and
    /// Let's go in the hold button's place; and no name kept, Pixfin waving without a line. The
    /// step-by-step test draws the page as it opens, the hold not begun, Pixfin waving "Ready to
    /// walk with Pip? Hold the button and watch!". Snapshots draw the grown-up jellyfish at rest - its tricks are SpriteKit, and the
    /// suite's Reduce Motion plays none - and glass as its opaque stand-in.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotCommitStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                for variant in CommitVariant.allCases where variant != .opening {
                    var state = OnboardingFeature.State(startingOn: .commit)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    // `displayScale` pinned to the device the axis models, because the tank's
                    // side is rounded to whole device pixels, as the trial offer's is.
                    let host = UIHostingController(
                        rootView: OnboardingScreenContent(
                            store: store,
                            reduceMotion: true,
                            forcedFillFraction: variant.fill
                        )
                        .snapshotLanguage(language)
                        .environment(\.displayScale, device.displayScale)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }
}

private enum NamingVariant: CaseIterable, Sendable {
    /// As the page opens: the jellyfish chosen and kept, in its own water, and the field
    /// holding the jellyfish's suggested name, as the companion page's Continue seeds it.
    /// Drawn by the step-by-step test rather than here.
    case opening
    /// A name of the reader's own at the 32-character cap.
    case longName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the companion page's Continue would have written it: the cases of
        // a parameterized test share one store for a persisted key, and the water written
        // here must not reach the pages drawn beside it.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: "jellyfish",
            companionJourneyID: CreatureCarouselRoster.journeyID(of: "jellyfish")
        ))
        state.companion = Self.jellyfish
        switch self {
        case .opening:  state.companionName = Self.jellyfish.defaultCompanionName
        case .longName: state.companionName = "Sir Reginald Bubblesworth Junior"
        }
    }

    var label: String {
        switch self {
        case .opening:  return "naming"
        case .longName: return "naming-long-name"
        }
    }
}

private enum CommitVariant: CaseIterable, Sendable {
    /// As the page opens: the jellyfish kept under "Pip", grown up in the page's water, and the ring
    /// round the hold button empty. Drawn by the step-by-step test rather than here.
    case opening
    /// Held half way: the ring half full.
    case halfway
    /// Complete, after one hold: the page's copy for a complete hold, the celebration aura round
    /// the companion, still under the suite's Reduce Motion, and Let's go in the hold button's
    /// place.
    case full
    /// No name kept, which the tour does not normally reach: "Ready to start walking?" over "Hold
    /// to see a few tricks.", the hold not begun.
    case noName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!

    /// How far the hold's ring is drawn: the shell's `forcedFillFraction`.
    var fill: Double {
        switch self {
        case .opening, .noName: 0
        case .halfway:          0.5
        case .full:             1
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the tour would have left it: the cases of a parameterized test share one
        // store for a persisted key, and the water and the name written here must not reach the
        // pages drawn beside it.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: Self.jellyfish.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: Self.jellyfish.id),
            companionName: self == .noName ? nil : "Pip"
        ))
        if self == .full {
            state.commitHold = OnboardingFeature.CommitHold(presses: 1, isHolding: false, isFull: true)
        }
    }

    var label: String {
        switch self {
        case .opening: return "commit"
        case .halfway: return "commit-halfway"
        case .full:    return "commit-full"
        case .noName:  return "commit-no-name"
        }
    }
}

private enum MeetVariant: CaseIterable, Sendable {
    /// As the page opens: the jellyfish chosen and kept, in its own water, at its first
    /// stage, under a name the reader gave it. Drawn by the step-by-step test rather than
    /// here. A short name of the reader's own rather than the species name the field
    /// suggests, which resolves in the process language and so would read English in every
    /// language's baseline.
    case opening
    /// A name at the 32-character cap, over the clownfish, whose first stage is a thin
    /// hatchling: the longest copy the page says, under the flattest creature.
    case longName
    /// No name kept: the page says "your companion".
    case noName
    /// The bar dragged to the jellyfish's middle line, its young medusa: the fill at 24,000 of
    /// 40,000 steps, the creature caught up with it, and the line under the bar naming the stage.
    case halfway
    /// The bar dragged to the end: a full bar, and the jellyfish grown up, a medusa.
    case grownUp

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let clownfish = CreatureCarouselRoster.species(id: "clownfish")!

    var companion: Species {
        switch self {
        case .opening, .noName, .halfway, .grownUp: Self.jellyfish
        case .longName:                             Self.clownfish
        }
    }

    var name: String? {
        switch self {
        case .opening, .halfway, .grownUp: "Pip"
        case .longName:                    "Sir Reginald Bubblesworth Junior"
        case .noName:                      nil
        }
    }

    /// Where the bar has been dragged to, and the companion grown to with it: nowhere before a
    /// drag. The stage-up to it has played, so the creature is drawn at the stage the fill has
    /// reached, and the bar opens its fill at that stage's line.
    var growth: OnboardingFeature.MeetGrowth {
        let last = companion.stageCount - 1
        switch self {
        case .opening, .longName, .noName:
            return OnboardingFeature.MeetGrowth()
        case .halfway:
            return OnboardingFeature.MeetGrowth(targetStage: 3, drawnStage: 3, hasDragged: true)
        case .grownUp:
            return OnboardingFeature.MeetGrowth(targetStage: last, drawnStage: last, hasDragged: true, hasGrownUp: true)
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the naming page's Continue would have written it: the cases of a
        // parameterized test share one store for a persisted key, and the water and the name
        // written here must not reach the pages drawn beside it.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.meetGrowth = growth
    }

    var label: String {
        switch self {
        case .opening:  return "meet"
        case .longName: return "meet-long-name"
        case .noName:   return "meet-no-name"
        case .halfway:  return "meet-halfway"
        case .grownUp:  return "meet-grown-up"
        }
    }
}

private enum DiverVariant: CaseIterable, Sendable {
    /// As the page opens after the meet page: the jellyfish kept under "Pip", in its own water,
    /// and the diver greeting it by that name. Drawn by the step-by-step test rather than here.
    case opening
    /// A name at the 32-character cap, over the clownfish's water: the longest greeting and
    /// sentence the page has.
    case longName
    /// No name kept, which the tour cannot reach: the diver waving with no line, and the
    /// sentence's no-name copy.
    case noName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let clownfish = CreatureCarouselRoster.species(id: "clownfish")!

    var companion: Species {
        switch self {
        case .opening, .noName: Self.jellyfish
        case .longName:         Self.clownfish
        }
    }

    var name: String? {
        switch self {
        case .opening:  "Pip"
        case .longName: "Sir Reginald Bubblesworth Junior"
        case .noName:   nil
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the meet page's Let's go would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water and the name
        // written here must not reach the pages drawn beside it. The page counts as "Step 5 of
        // 18" before the obstacles are kept, and draws the back arrow and the bar.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.watchPairing = .notPaired
    }

    var label: String {
        switch self {
        case .opening:  return "diver"
        case .longName: return "diver-long-name"
        case .noName:   return "diver-no-name"
        }
    }
}

private enum GoalVariant: CaseIterable, Sendable {
    /// As the page opens: nothing ticked, so Continue is dimmed, in the water of the
    /// jellyfish the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// Two goals ticked, apart rather than side by side so the page reads as one taking
    /// several answers, and Continue lit. Over the poison frog's flooded forest, which is
    /// bright in Light mode.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let poisonFrog = CreatureCarouselRoster.species(id: "poison-frog")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.poisonFrog
        }
    }

    var goals: Set<OnboardingProfile.Goal> {
        switch self {
        case .opening:  []
        case .answered: [.mood, .fitness]
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the naming page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water written here
        // must not reach the pages drawn beside it. The page does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip"
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection(goals)
    }

    var label: String {
        switch self {
        case .opening:  return "goal"
        case .answered: return "goal-answered"
        }
    }
}

private enum ActivityVariant: CaseIterable, Sendable {
    /// As the page opens: nothing chosen, so Continue is dimmed, in the water of the
    /// jellyfish the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// "On my feet a lot" chosen - a row in the middle, so the filled mark sits between two
    /// empty ones - and Continue lit. Over the betta's Quiet Pond, which is pale in Light mode.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let betta = CreatureCarouselRoster.species(id: "betta")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.betta
        }
    }

    var activity: OnboardingProfile.Activity? {
        switch self {
        case .opening:  nil
        case .answered: .onFeet
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the goal page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water written here
        // must not reach the pages drawn beside it. The page does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip",
            goals: [.energy]
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(activity)
    }

    var label: String {
        switch self {
        case .opening:  return "activity"
        case .answered: return "activity-answered"
        }
    }
}

private enum ObstaclesVariant: CaseIterable, Sendable {
    /// As the page opens: nothing ticked, so Continue is dimmed, in the water of the
    /// jellyfish the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// Two obstacles ticked, apart rather than side by side so the page reads as one taking
    /// several answers, and both in the rows a small phone shows above the pinned bar.
    /// Continue lit. Over the river dolphin's Night Lilies, violet deepening to magenta.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let riverDolphin = CreatureCarouselRoster.species(id: "river-dolphin")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.riverDolphin
        }
    }

    var obstacles: Set<OnboardingProfile.Obstacle> {
        switch self {
        case .opening:  []
        case .answered: [.forget, .weather]
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the activity page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water written here
        // must not reach the pages drawn beside it. The page does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip",
            goals: [.energy],
            activity: .someWalking
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection(obstacles)
    }

    var label: String {
        switch self {
        case .opening:  return "obstacles"
        case .answered: return "obstacles-answered"
        }
    }
}

private enum HowItHelpsVariant: CaseIterable, Sendable {
    /// As the page opens after the obstacles page's own answered variant: forgetting and the
    /// weather kept, two cards that both say the name, in the water of the jellyfish the tour
    /// kept. Drawn by the step-by-step test rather than here. A short name of the reader's own,
    /// as on the meet page, rather than the species name, which resolves in the process
    /// language and so would read English in every language's baseline.
    case opening
    /// Every obstacle kept, under a name at the 32-character cap: the most the page ever says.
    /// Over the clownfish's Tropical Reef Swim, which is bright in Light mode.
    case everyObstacle
    /// No name kept: the title says Pixfin, and the four cards that say the name say "your
    /// companion" instead - all four kept here, so every no-name sentence is drawn.
    case noName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let clownfish = CreatureCarouselRoster.species(id: "clownfish")!

    var companion: Species {
        switch self {
        case .opening, .noName: Self.jellyfish
        case .everyObstacle:    Self.clownfish
        }
    }

    var name: String? {
        switch self {
        case .opening:       "Pip"
        case .everyObstacle: "Sir Reginald Bubblesworth Junior"
        case .noName:        nil
        }
    }

    var obstacles: Set<OnboardingProfile.Obstacle> {
        switch self {
        case .opening:       [.forget, .weather]
        case .everyObstacle: Set(OnboardingProfile.Obstacle.allCases)
        case .noName:        [.forget, .weather, .boring, .motivation]
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the obstacles page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water, the name and
        // the obstacles written here must not reach the pages drawn beside it. The obstacles
        // kept are also what puts the page on the reader's path.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: obstacles
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection(obstacles)
    }

    var label: String {
        switch self {
        case .opening:       return "howItHelps"
        case .everyObstacle: return "howItHelps-every-obstacle"
        case .noName:        return "howItHelps-no-name"
        }
    }
}

private enum OtherAppsVariant: CaseIterable, Sendable {
    /// As the page opens: nothing chosen, so Continue is dimmed, in the water of the jellyfish
    /// the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// "No, Pixfin is my first" chosen, and Continue lit. Over the pond turtle's Petal Raft,
    /// which is bright in Light mode.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let pondTurtle = CreatureCarouselRoster.species(id: "japanese-pond-turtle")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.pondTurtle
        }
    }

    var answer: OnboardingProfile.OtherApps? {
        switch self {
        case .opening:  nil
        case .answered: .no
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the how-it-helps page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water written here
        // must not reach the pages drawn beside it. The obstacles kept put the page answering
        // them on the path before this one, which is what the progress bar counts. The page
        // does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip",
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather]
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(answer)
    }

    var label: String {
        switch self {
        case .opening:  return "otherApps"
        case .answered: return "otherApps-answered"
        }
    }
}

private enum OtherAppsReasonVariant: CaseIterable, Sendable {
    /// As the page opens: nothing chosen, so Continue is dimmed, in the water of the jellyfish
    /// the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// The streak row chosen, and Continue lit. Over the giant salamander's Maple Fall, which is
    /// bright in Light mode.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let giantSalamander = CreatureCarouselRoster.species(id: "giant-salamander")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.giantSalamander
        }
    }

    var reason: OnboardingProfile.OtherAppsReason? {
        switch self {
        case .opening:  nil
        case .answered: .streak
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the other-apps page's Continue would have left it after a yes: the
        // cases of a parameterized test share one store for a persisted key, and the water
        // written here must not reach the pages drawn beside it. The obstacles kept put the page
        // answering them on the path, and the yes kept puts this page on it, which is what the
        // progress bar counts: "Step 10 of 19". The page does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip",
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(reason)
    }

    var label: String {
        switch self {
        case .opening:  return "otherAppsReason"
        case .answered: return "otherAppsReason-answered"
        }
    }
}

private enum DifferentVariant: CaseIterable, Sendable {
    /// As the page opens after a yes and the streak: the streak's pair leading both cards in the
    /// heavier weight, then the numbers and forgetting, both of which say the name. In the water
    /// of the jellyfish the tour kept, under a short name of the reader's own, as on the meet
    /// page, rather than the species name, which resolves in the process language and so would
    /// read English in every language's baseline. Drawn by the step-by-step test rather than here.
    case opening
    /// A no: the first three pairs, none set apart, and no name kept, so the numbers and
    /// forgetting say "your companion". Over the koi's Dragon Gate.
    case answeredNoNoName
    /// A yes and "It was too much work", a reason outside the first three, leading the streak and
    /// the numbers, under a name at the 32-character cap. Over the piranha's Blackwater Night.
    case effortLongName
    /// A yes and "It got boring", the other reason outside the first three. Over the freshwater
    /// crab's Snow Viewing.
    case boring

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let koi = CreatureCarouselRoster.species(id: "koi")!
    static let piranha = CreatureCarouselRoster.species(id: "piranha")!
    static let freshwaterCrab = CreatureCarouselRoster.species(id: "freshwater-crab")!

    var companion: Species {
        switch self {
        case .opening:          Self.jellyfish
        case .answeredNoNoName: Self.koi
        case .effortLongName:   Self.piranha
        case .boring:           Self.freshwaterCrab
        }
    }

    var name: String? {
        switch self {
        case .opening, .boring: "Pip"
        case .answeredNoNoName: nil
        case .effortLongName:   "Sir Reginald Bubblesworth Junior"
        }
    }

    var triedOtherApps: OnboardingProfile.OtherApps {
        self == .answeredNoNoName ? .no : .yes
    }

    var reason: OnboardingProfile.OtherAppsReason? {
        switch self {
        case .opening:          .streak
        case .answeredNoNoName: nil
        case .effortLongName:   .effort
        case .boring:           .boring
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the page before it would have left it: the cases of a parameterized
        // test share one store for a persisted key, and the water, the name and the answers
        // written here must not reach the pages drawn beside it. The obstacles kept put the page
        // answering them on the path, and a yes the reason page as well, which is what the
        // progress bar counts: "Step 11 of 19" after a yes, "Step 10 of 18" after the no.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: triedOtherApps,
            otherAppsReasons: reason.map { [$0] }
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(triedOtherApps)
        state.otherAppsReason = OnboardingSelection(reason)
    }

    var label: String {
        switch self {
        case .opening:          return "different"
        case .answeredNoNoName: return "different-no-no-name"
        case .effortLongName:   return "different-effort-long-name"
        case .boring:           return "different-boring"
        }
    }
}

private enum SourceVariant: CaseIterable, Sendable {
    /// As the page opens after a yes and the streak: nothing chosen, so Continue is dimmed, in
    /// the water of the jellyfish the tour kept. Drawn by the step-by-step test rather than here.
    case opening
    /// "Searching the App Store" chosen, and Continue lit. Over the blacktip reef shark's Sunset
    /// Reef, which is bright in Light mode.
    case answered

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let blacktipReefShark = CreatureCarouselRoster.species(id: "blacktip-reef-shark")!

    var companion: Species {
        switch self {
        case .opening:  Self.jellyfish
        case .answered: Self.blacktipReefShark
        }
    }

    var source: OnboardingProfile.Source? {
        switch self {
        case .opening:  nil
        case .answered: .appStore
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the different page's Continue would have left it after a yes and the
        // streak: the cases of a parameterized test share one store for a persisted key, and the
        // water written here must not reach the pages drawn beside it. The obstacles kept put the
        // page answering them on the path, and the yes kept the reason page, which is what the
        // progress bar counts: "Step 12 of 19". The page does not say the name.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: "Pip",
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak]
        ))
        state.companion = companion
        state.companionName = "Pip"
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(source)
    }

    var label: String {
        switch self {
        case .opening:  return "source"
        case .answered: return "source-answered"
        }
    }
}

private enum PlacementVariant: CaseIterable, Sendable {
    /// As the page opens after a yes, the streak and a source, with no watch paired: three rows,
    /// nothing ticked, so Continue is dimmed, under the jellyfish Pip the tour kept, on the
    /// widget tile and in its water. Drawn by the step-by-step test rather than here.
    case opening
    /// A watch paired, so the Apple Watch's row is drawn, and the Home Screen and the watch
    /// ticked, under a name at the 32-character cap. Over the electric eel's water.
    case answeredLongName
    /// "Just in the app" ticked alone, with no name kept: the title says "your companion" and
    /// the tile the species' own name. Over the sea pig's Marine Snow.
    case appOnlyNoName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let electricEel = CreatureCarouselRoster.species(id: "electric-eel")!
    static let seaPig = CreatureCarouselRoster.species(id: "sea-pig")!

    var companion: Species {
        switch self {
        case .opening:          Self.jellyfish
        case .answeredLongName: Self.electricEel
        case .appOnlyNoName:    Self.seaPig
        }
    }

    var name: String? {
        switch self {
        case .opening:          "Pip"
        case .answeredLongName: "Sir Reginald Bubblesworth Junior"
        case .appOnlyNoName:    nil
        }
    }

    var pairing: OnboardingFeature.WatchPairing {
        self == .answeredLongName ? .paired : .notPaired
    }

    var placements: Set<OnboardingProfile.Placement> {
        switch self {
        case .opening:          []
        case .answeredLongName: [.homeScreen, .watch]
        case .appOnlyNoName:    [.appOnly]
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the source page's Continue would have left it after a yes and the
        // streak: the cases of a parameterized test share one store for a persisted key, and the
        // water, the name and the answers written here must not reach the pages drawn beside it.
        // The obstacles kept put the page answering them on the path, and the yes kept the reason
        // page, which is what the progress bar counts: "Step 13 of 19".
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(OnboardingProfile.Source.tiktok)
        state.watchPairing = pairing
        state.placements = OnboardingSelection(placements)
    }

    var label: String {
        switch self {
        case .opening:          return "placement"
        case .answeredLongName: return "placement-answered-long-name"
        case .appOnlyNoName:    return "placement-app-only-no-name"
        }
    }
}

private enum HealthKitVariant: CaseIterable, Sendable {
    /// As the page opens after a yes, the streak, a source and a place: "Let Pip see your steps"
    /// over the request's Continue, under the jellyfish Pip the tour kept, in its water. Drawn by
    /// the step-by-step test rather than here.
    case opening
    /// A name at the 32-character cap, with Health decided before the tour, so the bar draws the
    /// blocked state's status and Continue. Over the goldfish's Freshwater Drift,
    /// bright in Light mode, which no other onboarding baseline draws.
    case longNameBlocked

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let goldfish = CreatureCarouselRoster.species(id: "goldfish")!

    var companion: Species {
        switch self {
        case .opening:         Self.jellyfish
        case .longNameBlocked: Self.goldfish
        }
    }

    var name: String {
        switch self {
        case .opening:         "Pip"
        case .longNameBlocked: "Sir Reginald Bubblesworth Junior"
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the placement page's Continue would have left it after a yes, the
        // streak and a source: the cases of a parameterized test share one store for a persisted
        // key, and the water, the name and the answers written here must not reach the pages
        // drawn beside it. The obstacles kept put the page answering them on the path, and the
        // yes kept the reason page, which is what the progress bar counts: "Step 14 of 19".
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok,
            placements: [.homeScreen]
        ))
        state.companion = companion
        state.companionName = name
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(OnboardingProfile.Source.tiktok)
        state.watchPairing = .notPaired
        state.placements = OnboardingSelection([.homeScreen])
        state.healthKitAccessBlocked = self == .longNameBlocked
    }

    var label: String {
        switch self {
        case .opening:         return "healthKit"
        case .longNameBlocked: return "healthKit-long-name-blocked"
        }
    }
}

private enum WalkTimeVariant: CaseIterable, Sendable {
    /// As the page opens after a yes, the streak, a source, a place and Health's yes: "When can you
    /// usually walk?" over "Pip will nudge you then.", every row with its caption and nothing
    /// chosen, so Continue is dimmed, in the jellyfish Pip's water. Drawn by the step-by-step test
    /// rather than here.
    case opening
    /// The lunch row chosen and its picker moved to 13:15, under a name at the 32-character cap.
    /// Over the genji firefly's Firefly Dusk.
    case timeLongName
    /// "It changes day to day" chosen, with no name kept, after Health declined: no picker on any
    /// row. Over the viperfish's Deep Sea Descent.
    case variesNoName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let genjiFirefly = CreatureCarouselRoster.species(id: "genji-firefly")!
    static let viperfish = CreatureCarouselRoster.species(id: "viperfish")!

    var companion: Species {
        switch self {
        case .opening:      Self.jellyfish
        case .timeLongName: Self.genjiFirefly
        case .variesNoName: Self.viperfish
        }
    }

    var name: String? {
        switch self {
        case .opening:      "Pip"
        case .timeLongName: "Sir Reginald Bubblesworth Junior"
        case .variesNoName: nil
        }
    }

    var walkTime: OnboardingProfile.WalkTime? {
        switch self {
        case .opening:      nil
        case .timeLongName: OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 15)
        case .variesNoName: OnboardingProfile.WalkTime(option: .varies)
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the Health page would have left it after a yes, the streak, a source
        // and a place: the cases of a parameterized test share one store for a persisted key, and
        // the water, the name and the answers written here must not reach the pages drawn beside
        // it. The obstacles kept put the page answering them on the path, and the yes kept the
        // reason page, which is what the progress bar counts: "Step 15 of 19".
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok,
            placements: [.homeScreen]
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(OnboardingProfile.Source.tiktok)
        state.watchPairing = .notPaired
        state.placements = OnboardingSelection([.homeScreen])
        // Health's answer draws nothing on this page; it is set as the tour would leave it.
        state.healthKitConnected = self != .variesNoName
        state.healthKitAccessBlocked = self == .variesNoName
        state.walkTime = walkTime
    }

    var label: String {
        switch self {
        case .opening:      return "walkTime"
        case .timeLongName: return "walkTime-time-long-name"
        case .variesNoName: return "walkTime-varies-no-name"
        }
    }
}

private enum WeatherVariant: CaseIterable, Sendable {

    /// As the page opens after a time kept, never asked: "Pip will know when it's dry", the line
    /// led by the weather obstacle, 12:30 PM in the sky over the jellyfish's tank, and a Continue
    /// that asks for location. Drawn by the step-by-step test rather than here.
    case opening
    /// Declined, under a name at the 32-character cap, with no weather obstacle kept: the declined
    /// words, with Open Settings and Not now. Over the octopus's Moonlit Reef.
    case declinedLongName
    /// No name kept, and "It changes day to day", so no time in the sky. Over the seahorse's
    /// Tropical Reef Swim.
    case noName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let octopus = CreatureCarouselRoster.species(id: "octopus")!
    static let seahorse = CreatureCarouselRoster.species(id: "seahorse")!

    var companion: Species {
        switch self {
        case .opening:          Self.jellyfish
        case .declinedLongName: Self.octopus
        case .noName:           Self.seahorse
        }
    }

    var name: String? {
        switch self {
        case .opening:          "Pip"
        case .declinedLongName: "Sir Reginald Bubblesworth Junior"
        case .noName:           nil
        }
    }

    var walkTime: OnboardingProfile.WalkTime {
        switch self {
        case .opening:          OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        case .declinedLongName: OnboardingProfile.WalkTime(option: .morning, hour: 8, minute: 0)
        case .noName:           OnboardingProfile.WalkTime(option: .varies)
        }
    }

    var obstacles: Set<OnboardingProfile.Obstacle> {
        self == .declinedLongName ? [.forget] : [.forget, .weather]
    }

    var authorization: LocationAuthorization {
        self == .declinedLongName ? .denied : .notDetermined
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the walk-time page's Continue would have left it: the cases of a
        // parameterized test share one store for a persisted key, and the water, the name and
        // the answers written here must not reach the pages drawn beside it.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: obstacles,
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok,
            placements: [.homeScreen],
            walkTime: walkTime
        ))
        state.companion = companion
        state.companionName = name ?? ""
        state.watchPairing = .notPaired
        state.healthKitConnected = true
        state.walkTime = walkTime
        state.locationAuthorization = authorization
    }

    var label: String {
        switch self {
        case .opening:          return "weather"
        case .declinedLongName: return "weather-declined-long-name"
        case .noName:           return "weather-no-name"
        }
    }
}

private enum RemindersVariant: CaseIterable, Sendable {

    /// The day the reminder's picture counts its next stage from: Saturday, 26 September 2026, at
    /// noon UTC, which is that day from UTC-11 to UTC+11, so the picture says "Next stage by
    /// Sunday" whatever day a baseline is recorded on. The plan page's Thursday would draw Friday.
    static let today = Date(timeIntervalSince1970: 1_790_424_000)

    /// As the page opens after a time kept, never asked: "Pip will remind you at 12:30 PM" over
    /// the reminder as it lands on the Lock Screen, and a Continue that asks for notifications,
    /// in the jellyfish Pip's water. Drawn by the step-by-step test rather than here.
    case opening
    /// Declined before the page, under a name at the 32-character cap: the reminders sheet's
    /// words for the state, with Open Settings and Not now. Over the octopus's Moonlit Reef.
    case declinedLongName
    /// No name kept, and the evening row moved to 19:45. Over the seahorse's Tropical Reef Swim.
    case noName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let octopus = CreatureCarouselRoster.species(id: "octopus")!
    static let seahorse = CreatureCarouselRoster.species(id: "seahorse")!

    var companion: Species {
        switch self {
        case .opening:          Self.jellyfish
        case .declinedLongName: Self.octopus
        case .noName:           Self.seahorse
        }
    }

    var name: String? {
        switch self {
        case .opening:          "Pip"
        case .declinedLongName: "Sir Reginald Bubblesworth Junior"
        case .noName:           nil
        }
    }

    var walkTime: OnboardingProfile.WalkTime {
        switch self {
        case .opening:          OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        case .declinedLongName: OnboardingProfile.WalkTime(option: .morning, hour: 8, minute: 0)
        case .noName:           OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 45)
        }
    }

    var authorization: NotificationAuthorization {
        self == .declinedLongName ? .denied : .notDetermined
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the walk-time page's Continue would have left it after a yes, the
        // streak, a source, a place, Health's yes and a time: the cases of a parameterized test
        // share one store for a persisted key, and the water, the name and the answers written
        // here must not reach the pages drawn beside it. The time kept puts this page on the
        // path, which is what the progress bar counts: "Step 17 of 20".
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok,
            placements: [.homeScreen],
            walkTime: walkTime
        ))
        state.$reminderSchedule = Shared(value: [])
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(OnboardingProfile.Source.tiktok)
        state.watchPairing = .notPaired
        state.placements = OnboardingSelection([.homeScreen])
        // Health's answer draws nothing on this page; it is set as the tour would leave it.
        state.healthKitConnected = true
        state.walkTime = walkTime
        state.notificationAuthorization = authorization
    }

    var label: String {
        switch self {
        case .opening:          return "reminders"
        case .declinedLongName: return "reminders-declined-long-name"
        case .noName:           return "reminders-no-name"
        }
    }
}

private enum BuildingVariant: CaseIterable, Sendable {
    /// Part of the way through, after a yes, the streak, a source, a place, Health's yes, a lunch
    /// walk at 12:30 and the reminder set: "Building Pip's plan" over 60%, the Health and pace rows
    /// ticked, the goal row being worked on and named on the line under the bar, and the reminder
    /// and tank rows waiting, and the diving buddy already in the corner under the checklist, as it
    /// is for the whole build, in the jellyfish Pip's water. Drawn by the step-by-step test rather
    /// than here.
    case opening
    /// Every row ticked and the bar at 100%, "Your plan is ready" on the line, under a name at the
    /// 32-character cap and with the reminder at 19:45, and the diving buddy peeking in at the
    /// bottom trailing corner with "Let's grow" the long name "together", shrunk where the room
    /// under the checklist is short. Over the blue tang's Sunset Reef.
    case finishedLongName
    /// The ready state as most readers meet it: every row ticked under "Pip", the reminder at
    /// 12:30, and the diving buddy in the corner under the checklist, waving, its line "Let's grow
    /// Pip together. I'll be here for every milestone." drawn whole. On the smallest phones it is
    /// drawn smaller to keep clear of the checklist. In the jellyfish Pip's water.
    case readyWithDiver
    /// The page's first frame: 0%, nothing begun, and the line naming the first row. Health
    /// declined and "It changes day to day", so there is no Health row and no reminder row, and no
    /// name kept, so the diving buddy, there from the first frame, waves without a line. Over the
    /// arapaima's Blackwater Night.
    case startNoName

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let blueTang = CreatureCarouselRoster.species(id: "blue-tang")!
    static let arapaima = CreatureCarouselRoster.species(id: "arapaima")!

    var companion: Species {
        switch self {
        case .opening, .readyWithDiver: Self.jellyfish
        case .finishedLongName:         Self.blueTang
        case .startNoName:              Self.arapaima
        }
    }

    var name: String? {
        switch self {
        case .opening, .readyWithDiver: "Pip"
        case .finishedLongName:         "Sir Reginald Bubblesworth Junior"
        case .startNoName:              nil
        }
    }

    var walkTime: OnboardingProfile.WalkTime {
        switch self {
        case .opening, .readyWithDiver: OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        case .finishedLongName:         OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 45)
        case .startNoName:      OnboardingProfile.WalkTime(option: .varies)
        }
    }

    /// Health's answer, which decides whether the loader has a Health row.
    var stepsReadable: Bool { self != .startNoName }

    /// How many of the clock's beats have arrived. Each begins the next row, ticking the one
    /// before it, and the one past the last row ticks that, the read being in.
    var beats: Int {
        switch self {
        case .opening:                          3
        case .finishedLongName, .readyWithDiver: 6
        case .startNoName:                      0
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the reminders page, or the walk-time page after "It changes day to
        // day", would have left it after a yes, the streak, a source and a place: the cases of a
        // parameterized test share one store for a persisted key, and the water, the name and the
        // answers written here must not reach the pages drawn beside it. The page draws no
        // progress bar, but counts as "Step 19 of 21" after a reminders page and "Step 18 of 20"
        // without one.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name,
            goals: [.energy],
            activity: .someWalking,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak],
            source: .tiktok,
            placements: [.homeScreen],
            walkTime: walkTime
        ))
        state.$reminderSchedule = Shared(value: [])
        state.companion = companion
        state.companionName = name ?? ""
        state.goals = OnboardingSelection([.energy])
        state.activity = OnboardingSelection(OnboardingProfile.Activity.someWalking)
        state.obstacles = OnboardingSelection([.forget, .weather])
        state.otherApps = OnboardingSelection(OnboardingProfile.OtherApps.yes)
        state.otherAppsReason = OnboardingSelection(OnboardingProfile.OtherAppsReason.streak)
        state.source = OnboardingSelection(OnboardingProfile.Source.tiktok)
        state.watchPairing = .notPaired
        state.placements = OnboardingSelection([.homeScreen])
        state.healthKitConnected = stepsReadable
        state.healthKitAccessBlocked = !stepsReadable
        state.walkTime = walkTime
        // A time kept means the reminders page came before, and it set the reminder.
        if walkTime.timeOfDay != nil { state.remindersGranted = true }
        var loader = OnboardingFeature.PlanLoader(rows: state.planLoaderRows)
        for _ in 0..<beats { loader.advance(readLanded: true) }
        state.planLoader = loader
    }

    var label: String {
        switch self {
        case .opening:          return "building"
        case .finishedLongName: return "building-finished-long-name"
        case .readyWithDiver:   return "building-ready-with-diver"
        case .startNoName:      return "building-start-no-name"
        }
    }
}

private enum CompanionVariant: CaseIterable, Sendable {
    /// The loop's first creature chosen, on the page it was chosen on.
    case chosen

    func apply(to state: inout OnboardingFeature.State) {
        switch self {
        case .chosen: state.companion = CreatureCarouselRoster.species(id: "giant-squid")
        }
    }

    var label: String {
        switch self {
        case .chosen: return "companion-chosen"
        }
    }
}

private enum ConceptVariant: CaseIterable, Sendable {
    /// The wheel's second slide: the Progress tab on the phone, "A plan made for you" under it.
    case planSlide
    /// The wheel's third slide: the Gallery on the phone, "Collect them all" under it.
    case collectionSlide
    /// StoreKit has said the reader pays: "Welcome back. Skip ahead".
    case skipAhead

    /// The entitlement is pinned in every variant rather than read off the slice the suite's
    /// other tests share, so only the variant that means to draw Skip ahead ever does.
    func apply(to state: inout OnboardingFeature.State) {
        switch self {
        case .planSlide:
            state.$entitlement = Shared(value: .notSubscribed)
            state.conceptTurns = 1
            state.conceptSlidesSeen = [.tank, .plan]
        case .collectionSlide:
            state.$entitlement = Shared(value: .notSubscribed)
            state.conceptTurns = 2
            state.conceptSlidesSeen = [.tank, .plan, .collection]
        case .skipAhead:
            state.$entitlement = Shared(value: .lifetime)
        }
    }

    var label: String {
        switch self {
        case .planSlide:        return "concept-plan-slide"
        case .collectionSlide:  return "concept-collection-slide"
        case .skipAhead:        return "concept-skip-ahead"
        }
    }
}

private enum PlanVariant: CaseIterable, Sendable {
    /// A week came back: 4,300 a day, which plans 4,800 - 8,000 a day by Sunday, 8 November -
    /// and the jellyfish Pip grows up in about eight days, the first three in about four weeks,
    /// after the energy and mood goals and a reminder at 12:30. In the jellyfish's water. Drawn by
    /// the step-by-step test rather than here.
    case opening
    /// No steps came back, after a sitting reader said so: 3,500 a day, which reaches 8,000 a day
    /// on Thursday, 26 November, over the ask. No companion card, since without steps nothing
    /// grows. The weight and mood goals and a reminder at 8:00. Over the rosy bitterling's Snow
    /// Viewing.
    case noSteps
    /// The Settings replay of an install whose tour never asked, with no tank running: a week of
    /// 9,800 a day plans 10,300, past the target, so the card is "Already past the target" over the
    /// plan's scale rather than a line, and the fourth tank's 60,000 steps are about six days. No
    /// name, no creature, no first three and no answers. Over Still Water. Named for the sentence
    /// the page said before the scale, "Keep it there", so its baselines keep their files.
    case replayKeepItThere
    /// A week of 1,500 a day plans 2,000: the encouragement in place of days, under a name at the
    /// 32-character cap, and the line rising for twelve weeks, to Thursday, 17 December. The habit
    /// goal, and "It changes day to day", so no reminder. Over the silver arowana's Night Lilies.
    case encouragementLongName
    /// Readable, but too little of the week: an "on my feet" reader's 7,500 a day, 8,000 by
    /// Thursday, 1 October, with every goal, a reminder at 19:45 and "How we set it" open, drawn
    /// scrolled to its end. Over the medaka's Maple Fall.
    case noWeekEnd

    /// The day every plan page baseline is drawn on, and page one's phone, so the day a plan
    /// reaches its target does not change with the day a baseline is recorded: Thursday, 24
    /// September 2026, at noon UTC, which is that day from UTC-11 to UTC+11.
    static let today = Date(timeIntervalSince1970: 1_790_251_200)

    static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    static let rosyBitterling = CreatureCarouselRoster.species(id: "rosy-bitterling")!
    static let silverArowana = CreatureCarouselRoster.species(id: "silver-arowana")!
    static let medaka = CreatureCarouselRoster.species(id: "medaka")!

    /// The tour's companion, or `nil` for the replay's install, whose tour never chose one.
    var companion: Species? {
        switch self {
        case .opening:               Self.jellyfish
        case .noSteps:               Self.rosyBitterling
        case .replayKeepItThere:     nil
        case .encouragementLongName: Self.silverArowana
        case .noWeekEnd:             Self.medaka
        }
    }

    var name: String? {
        switch self {
        case .opening, .noSteps, .noWeekEnd: "Pip"
        case .replayKeepItThere:              nil
        case .encouragementLongName:          "Sir Reginald Bubblesworth Junior"
        }
    }

    /// The week Health gave, or `nil` for too little of one or none.
    var stepPace: StepPace? {
        switch self {
        case .opening:               StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        case .replayKeepItThere:     StepPace(dailyAverage: 9_800, daysToGrowUp: 6)
        case .encouragementLongName: StepPace(dailyAverage: 1_500, daysToGrowUp: nil)
        case .noSteps, .noWeekEnd:   nil
        }
    }

    var activity: OnboardingProfile.Activity? {
        switch self {
        case .opening, .encouragementLongName: .someWalking
        case .noSteps:                         .sitting
        case .noWeekEnd:                       .onFeet
        case .replayKeepItThere:               nil
        }
    }

    var goals: Set<OnboardingProfile.Goal>? {
        switch self {
        case .opening:               [.energy, .mood]
        case .noSteps:               [.weight, .mood]
        case .replayKeepItThere:     nil
        case .encouragementLongName: [.habit]
        case .noWeekEnd:             Set(OnboardingProfile.Goal.allCases)
        }
    }

    /// The walk time kept, and with a time the reminder the reminders page set at it.
    var walkTime: OnboardingProfile.WalkTime? {
        switch self {
        case .opening:               OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        case .noSteps:               OnboardingProfile.WalkTime(option: .morning, hour: 8, minute: 0)
        case .replayKeepItThere:     nil
        case .encouragementLongName: OnboardingProfile.WalkTime(option: .varies)
        case .noWeekEnd:             OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 45)
        }
    }

    /// Where the page is scrolled to: its end for the variant drawing the cards below a phone's
    /// fold, and the top, as the page opens, for the rest.
    var scrollAnchor: UnitPoint? {
        self == .noWeekEnd ? .bottom : nil
    }

    /// The page as this variant draws it: the tour's, or for the replay the Settings replay's.
    var state: OnboardingFeature.State {
        var state = OnboardingFeature.State(showsCloseButton: self == .replayKeepItThere)
        state.step = .plan
        apply(to: &state)
        return state
    }

    func apply(to state: inout OnboardingFeature.State) {
        // Value-backed, as the tour would have left it: the cases of a parameterized test share
        // one store for a persisted key, and the water, the name, the answers and the counters
        // written here must not reach the pages drawn beside it.
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion?.id,
            companionJourneyID: companion.flatMap { CreatureCarouselRoster.journeyID(of: $0.id) },
            companionName: name,
            goals: goals,
            activity: activity,
            walkTime: walkTime
        ))
        state.$reminderSchedule = Shared(value: [])
        state.$currentTank = Shared<Tank?>(value: nil)
        state.$currentLifetimeSteps = Shared(value: 0)
        // Three tanks raised before the replay, so the page projects onto the fourth; none
        // before a first run.
        state.$lifetimeTanksStarted = Shared(value: self == .replayKeepItThere ? 3 : 0)
        state.healthKitConnected = self != .noSteps
        state.healthKitAccessBlocked = self == .noSteps
        state.stepPace = stepPace
        // A time kept means the reminders page came before, and it set the reminder. The
        // replay has no reminders page.
        if walkTime?.timeOfDay != nil { state.remindersGranted = true }
        state.showsHowWeSetIt = self == .noWeekEnd
    }

    var label: String {
        switch self {
        case .opening:               return "plan"
        case .noSteps:               return "plan-no-steps"
        case .replayKeepItThere:     return "plan-replay-keep-it-there"
        case .encouragementLongName: return "plan-encouragement-long-name"
        case .noWeekEnd:             return "plan-no-week-end"
        }
    }
}

private enum PermissionVariant: CaseIterable, Sendable {
    case healthKitConnected, healthKitBlocked
    /// A Health request that threw: still on the **Health** step, with the failure alert
    /// over it. Worth a baseline because the alert is the only thing telling the user
    /// Health didn't connect, and because this pairing is the fix for a real defect - an
    /// earlier cut moved on first, which put this alert over the screen that used to
    /// follow and changed the backdrop and page dots behind the modal. The copy has to
    /// keep pointing at the Health app, since dismissing moves on rather than retrying.
    case healthFailedAlert

    /// Every variant is the Health screen now - it is the only permission page left.
    var step: OnboardingFeature.Step { .healthKit }

    func apply(to state: inout OnboardingFeature.State) {
        switch self {
        case .healthKitConnected:   state.healthKitConnected = true
        case .healthKitBlocked:     state.healthKitAccessBlocked = true
        case .healthFailedAlert:
            // `healthKitConnected` stays false: the point of moving on is that the user
            // isn't stranded, never that the grant is assumed. The flag is seeded too, so
            // the state is the real one the reducer produces rather than a look-alike.
            state.advancesAfterErrorAlert = true
            state.errorAlert.alert = expectedErrorAlert(
                title: OnboardingFeature.errorTitle,
                message: OnboardingFeature.healthKitErrorMessage
            )
        }
    }

    /// Drives `SnapshotAlertOverlay`. A real `.alert(_:)` presents through a separate
    /// window that `snapshotView` doesn't capture, so the seeded state above keeps the
    /// runtime path honest while the overlay is what actually appears in the image.
    var showsErrorAlert: Bool { self == .healthFailedAlert }

    var label: String {
        switch self {
        case .healthKitConnected:   return "healthKit-connected"
        case .healthKitBlocked:     return "healthKit-blocked"
        case .healthFailedAlert:    return "health-failed-alert"
        }
    }
}

extension OnboardingFeature.Step {
    fileprivate var label: String {
        switch self {
        case .concept:         return "concept"
        case .companion:       return "companion"
        case .naming:          return "naming"
        case .meet:            return "meet"
        case .diver:           return "diver"
        case .goal:            return "goal"
        case .activity:        return "activity"
        case .obstacles:       return "obstacles"
        case .howItHelps:      return "howItHelps"
        case .otherApps:       return "otherApps"
        case .otherAppsReason: return "otherAppsReason"
        case .different:       return "different"
        case .source:          return "source"
        case .placement:       return "placement"
        case .healthKit:       return "healthKit"
        case .walkTime:        return "walkTime"
        case .weather:         return "weather"
        case .reminders:       return "reminders"
        case .building:        return "building"
        case .plan:            return "plan"
        case .commit:          return "commit"
        }
    }
}

#endif
