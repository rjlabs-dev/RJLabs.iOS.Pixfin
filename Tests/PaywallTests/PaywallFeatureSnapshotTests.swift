#if os(iOS)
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

@testable import Paywall

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct PaywallFeatureSnapshotTests {

    /// The moment the prices page's photograph shows: Thursday, 24 September 2026, at noon UTC, an
    /// autumn day in the north, so the baselines do not change with the season they are recorded in.
    static let parkNow = Date(timeIntervalSince1970: 1_790_251_200)

    /// The prices page, the standard sheet's only page and the guided flow's last. It is laid out
    /// to fit the screen - the park photograph takes whatever the words leave - so it renders
    /// through a hosting controller at the device's own size, as the guided pages below do,
    /// rather than at the height of its content. The iPhone the axis models is the 12 mini, the
    /// phone the page is built to fit without scrolling.
    ///
    /// **The navigation bar is not in these captures**, Restore included: it belongs to the
    /// navigation stack `PaywallView` builds, which is not here. The UI tests cover it. The
    /// status bar's height is the device's top safe-area inset, and the home indicator's its
    /// bottom one, standing in for the window's that `PaywallView` reads, so the headline never
    /// runs up under the status bar, and the purchase button stands clear of the home indicator.
    ///
    /// reduceMotion: true holds the photograph's screen still. Injected as a value because the
    /// accessibilityReduceMotion environment key is read-only.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: variant.state, reducer: { PaywallFeature() })
                }
                let host = UIHostingController(
                    rootView: PaywallGuidedContent(
                        store: store,
                        reduceMotion: true,
                        statusBarHeight: device.config.safeArea.top,
                        homeIndicatorHeight: device.config.safeArea.bottom
                    )
                    .background(PaywallBackdrop())
                    .sceneOverlayBackdrop(brightInLightMode: true)
                    .snapshotLanguage(language)
                    .environment(\.displayScale, device.displayScale)
                    .preferredColorScheme(theme.colorScheme)
                    .snapshotGlassDisabled()
                    .snapshotTankParticlesDisabled()
                    .snapshotCreatureScenesDisabled()
                    // The park in autumn, whatever the season the suite runs in.
                    .environment(\.paywallParkNow, Self.parkNow)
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

    /// The prices page's states, on the standard sheet's state, which opens straight on them:
    /// the launch gate with nobody chosen, so the photograph's phone shows the showcase's
    /// stand-in betta.
    ///
    /// `lifetimeSelected` is gone with the Lifetime card, and `stepPace` / `stepPaceUnhurried`
    /// with the plan the old hero said under its headline: the showcase draws the reader's
    /// plan, and `GuidedVariant` covers it. `withRecovery` and `recoveryWithoutPrice` went with
    /// the offer of the monthly plan in the timeline's place: a cancel opens the special offer
    /// over the whole paywall now, which `SpecialOfferVariant` covers. `trialUnavailable` and
    /// `notificationsOff` went with the timeline, which was all they changed.
    enum Variant: String, CaseIterable, Sendable {
        case `default`
        case monthlySelected
        case withError
        case withRestoreMessage
        case pricesLoading
        case pricesFailed
        case creatureChosen

        var state: PaywallFeature.State {
            var state = PaywallFeature.State(entryPoint: .launchGate, presentation: .standard)
            // Seed the StoreKit-localized prices the running app loads on
            // `.onLoad` (the page under test doesn't fire effects), so the plan
            // cards render real figures. The price-load variants below override
            // this to exercise the skeleton + retry states.
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            state.priceLoadState = .loaded
            switch self {
            case .default:
                // Yearly is the default selectedPlan per PaywallFeature.State.init,
                // so this variant covers the most common entry-state: "Most popular"
                // over the yearly card, "$3.75/month" beside the monthly card's
                // "$9.99/month".
                break
            case .monthlySelected:
                // The monthly card in the accent and the yearly one in grey. The button
                // says Continue either way.
                state.selectedPlan = .monthly
            case .withError:
                // In the reassurance line's place, over the button.
                state.errorMessage = .purchaseFailed
            case .withRestoreMessage:
                state.restoreMessage = .nothingToRestore
            case .pricesLoading:
                // No prices yet: redacted figures on both cards.
                state.productInfos = [:]
                state.priceLoadState = .loading
            case .pricesFailed:
                // Fetch failed: the skeleton plus the tap-to-retry control, which
                // takes its height from the photograph.
                state.productInfos = [:]
                state.priceLoadState = .failed
            case .creatureChosen:
                // A creature chosen on the new-tank gate's carousel: it swims on the
                // photograph's phone, and the purchase button carries it.
                // Seated on this standard-shaped state because only the guided flow can
                // make the choice, which is why the reducer is not asked to.
                state.chosenSpecies = BundledSpeciesRepository().species(id: "jellyfish")
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The special offer, over the paywall after a cancel at Apple's sheet: the column drawn at the
    /// device's size over the paywall's Open Water, as `PaywallSpecialOfferScreen` draws it.
    ///
    /// **The navigation bar is not in these captures**, the close button included: it belongs to
    /// the navigation stack the screen builds, which is not here. The UI tests cover it. The
    /// column is pushed down by the bar's height, so it sits where it would under it.
    ///
    /// The page scale is worked out from the device's size, as the screen's own reader does, so
    /// the iPad's capture is drawn larger as the device draws it.
    @Test(arguments: SpecialOfferVariant.allCases, SnapshotLanguage.allCases)
    func snapshotSpecialOffer(variant: SpecialOfferVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: variant.state, reducer: { PaywallFeature() })
                }
                let size = device.config.size ?? CGSize(width: device.width, height: 812)
                let navigationBar: CGFloat = 44
                let pageScale = PaywallPageScale.scale(
                    width: size.width,
                    room: size.height - device.config.safeArea.top - navigationBar - device.config.safeArea.bottom,
                    referenceRoom: PaywallSpecialOfferScreen.Metrics.scaleReferenceHeight,
                    textGrowth: 1
                )
                let host = UIHostingController(
                    rootView: PaywallSpecialOfferContent(store: store, reduceMotion: true)
                        .environment(\.paywallPageScale, pageScale)
                        .padding(.top, navigationBar)
                        .background(PaywallBackdrop())
                        .sceneOverlayBackdrop(brightInLightMode: true)
                        .snapshotLanguage(language)
                        .environment(\.displayScale, device.displayScale)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
                    // The park in autumn, whatever the season the suite runs in.
                    .environment(\.paywallParkNow, Self.parkNow)
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "special-offer-\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The gift a cancel at Apple's sheet puts up in front of the special offer, drawn as
    /// `PaywallGiftScreen` draws it over the paywall's Open Water, with the tour's jellyfish on its
    /// button. Its close button is in the navigation bar and not in the capture, as the offer's.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotGift(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: Self.giftState, reducer: { PaywallFeature() })
                }
                let size = device.config.size ?? CGSize(width: device.width, height: 812)
                let navigationBar: CGFloat = 44
                let pageScale = PaywallPageScale.scale(
                    width: size.width,
                    room: size.height - device.config.safeArea.top - navigationBar - device.config.safeArea.bottom,
                    referenceRoom: PaywallSpecialOfferScreen.Metrics.scaleReferenceHeight,
                    textGrowth: 1
                )
                let host = UIHostingController(
                    rootView: PaywallGiftContent(store: store, reduceMotion: true)
                        .environment(\.paywallPageScale, pageScale)
                        .padding(.top, navigationBar)
                        .background(PaywallBackdrop())
                        .sceneOverlayBackdrop(brightInLightMode: true)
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
                    named: "gift-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The state a cancel at Apple's sheet leaves on the tour's paywall: prices in, the gift up.
    static var giftState: PaywallFeature.State {
        let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")
        var state = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: jellyfish.map {
                .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id), name: "Pip")
            }
        )
        state.step = .plans
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        state.priceLoadState = .loaded
        state.showsGift = true
        return state
    }

    /// The special offer's states. Each is the state a cancel at Apple's sheet leaves: the
    /// prices fetched, the offer up.
    enum SpecialOfferVariant: String, CaseIterable, Sendable {
        /// The tour's reader, who can still start a free trial: the coral "80% off" card, $119.88
        /// struck beside $22.99/year over "80% less than monthly rate!", "Cancel anytime"
        /// over the button with the tour's jellyfish on it, and "3 days free, then $22.99 a
        /// year" over Terms · Privacy · Restore under it.
        case trial
        /// An Apple ID that has had a free trial already, and no creature chosen: the terms say
        /// how the year renews, and the button carries no disc.
        case noTrial
        /// Backed out of Apple's sheet over the offer's own purchase: "Purchase canceled." where
        /// "Cancel anytime" was, the offer still up.
        case cancelled

        var state: PaywallFeature.State {
            var state: PaywallFeature.State
            switch self {
            case .trial, .cancelled:
                let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")
                state = PaywallFeature.State(
                    entryPoint: .onboardingCompleted,
                    presentation: .guided,
                    companion: jellyfish.map {
                        .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id), name: "Pip")
                    }
                )
            case .noTrial:
                state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
            }
            state.step = .plans
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            state.priceLoadState = .loaded
            state.showsSpecialOffer = true
            switch self {
            case .trial:
                break
            case .noTrial:
                state.productInfos[.yearlyDiscount] = SubscriptionProductInfo.mocksByPlan[.yearlyDiscount]?.withTrialAvailable(false)
            case .cancelled:
                state.errorMessage = .purchaseCancelled
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The guided flow's pages are viewport-sized, drawn one at a time as in onboarding, so
    /// they render through a hosting controller at device size, composed behind the same
    /// backdrop `PaywallView` uses. The carousel and the showcase are here, and the prices page
    /// twice, as the tour's reader reaches it: with the free trial and with it used up. Nothing
    /// here sends `.onLoad` - `PaywallView` does, and it is not in these captures - so the
    /// seeded prices, week and notification answer drive the pages.
    ///
    /// **The navigation bar is not in these captures**, the back arrow and Restore included:
    /// they are toolbar items of the navigation stack `PaywallView` builds, which is not here
    /// either. The UI tests cover them.
    ///
    /// `displayScale` is pinned to the device the axis models because the opening page's
    /// carousel and the prices page's wall round their sizes to whole device pixels, so an
    /// unpinned one would lay them out differently on a 3x host than a 2x one. It pins the
    /// layout only - the raster scale still comes from the runner.
    ///
    /// The showcase's companion swims in a `CreatureShowcaseView`, whose `SpriteView` renders
    /// nothing offscreen, so the creature is drawn at rest (`snapshotCreatureScenesDisabled`).
    @Test(arguments: GuidedVariant.allCases, SnapshotLanguage.allCases)
    func snapshotGuided(variant: GuidedVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let (store, snapshotDependencies) = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                    $0.date = .constant(Self.parkNow)
                } operation: {
                    @Dependency(\.self) var dependencies
                    return (Store(initialState: variant.state, reducer: { PaywallFeature() }), dependencies)
                }
                let host = UIHostingController(
                    rootView: PaywallGuidedContent(
                        store: store,
                        reduceMotion: true,
                        statusBarHeight: device.config.safeArea.top,
                        homeIndicatorHeight: device.config.safeArea.bottom
                    )
                    .background(PaywallBackdrop())
                    .sceneOverlayBackdrop(brightInLightMode: true)
                    .snapshotLanguage(language)
                    .environment(\.displayScale, device.displayScale)
                    .preferredColorScheme(theme.colorScheme)
                    .snapshotGlassDisabled()
                    .snapshotTankParticlesDisabled()
                    .snapshotCreatureScenesDisabled()
                    // Pass the configured values so SwiftUI can install them during rendering.
                    .environment(\.dependencies, snapshotDependencies)
                    // The park in autumn, whatever the season the suite runs in.
                    .environment(\.paywallParkNow, Self.parkNow)
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "guided-\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The guided flow's opening page, its showcase, and the prices as the tour's reader
    /// reaches them. The prices page's other states are `Variant`'s. The trial offer and the
    /// trial reminder had variants here until those two pages went, and `trial` and
    /// `valueTrialUsed` before them, for the trial timeline the two pages replaced. The walk
    /// page's six (`walk`, `walkPastTarget`, `walkNoWeek`, `walkReading`, `walkLongName`,
    /// `walkGate`) became the showcase's when the walk page was folded into it. Each showcase
    /// case is its loop's first scene as it opens: the progress segments, all empty, over the
    /// opening's sentence, "This is Pip, all grown up.", drawn whole across the top of the stage
    /// over its picture, the companion grown on its completed tank.
    ///
    /// Every tour case is seeded through the init the tour's answers reach, rather than by
    /// writing them, so no case of this suite can seed another's.
    enum GuidedVariant: String, CaseIterable, Sendable {
        /// The new-tank gate's first page, the one paywall that opens on the carousel.
        case value
        /// The first tank in the loop chosen: its ring and its check, and the creature on
        /// the Continue button. The row is at rest under the suite's Reduce Motion, so the
        /// jellyfish's tank is the one in view.
        case valueChosen
        /// A reader who already walks 11,100 a day: the tank's goal is 11,600.
        case showcasePastTarget
        /// A reader Health gave no week for: the plan starts at the 5,000 the tour's answers set.
        case showcaseNoWeek
        /// The first frame, before Health has answered: a spinner in place of the stage, and the
        /// sentence and the progress laid out but not drawn.
        case showcaseReading
        /// The tallest the heading and the sentence get: a name at the 32-character cap, over
        /// the viperfish, the sentence wrapping within its three lines' room.
        case showcaseLongName
        /// A new-tank gate's reader one page on from the carousel, where they chose the octopus,
        /// which the tour never named: the heading uses its suggested name.
        case showcaseGate
        /// The paywall the tour opens once its companion page has chosen, for an account
        /// that has used its trial: the prices, and the tour's
        /// creature on the purchase button. With no free trial to offer, nothing on the page
        /// changes but Apple's sheet.
        case tourPlans
        /// The paywall the tour opens, on its first page: "Your days with Pip" over the
        /// jellyfish Pip grown up, "This is Pip, all grown up." across the top of the stage, and
        /// "No payment due now" over "Try for $0.00". The loop's first scene, which is what the
        /// page shows before it moves.
        case showcase
        /// The prices the tour's reader reaches from the showcase: the park photograph with the
        /// tour's jellyfish on its phone, and "Unlock Pixfin to reach your step goal" and the two
        /// plans hanging under it with the badge on the yearly one. At the device's own size, which is the point: on the 12 mini
        /// the axis models, the whole page fits with no scrolling.
        case plans
        /// The reminder page the showcase leads to while the trial can be started: "When should
        /// we remind you before your trial ends?" over the jellyfish with its bell, the two days
        /// a trial started on the suite's fixed day would be reminded on, "2 days before"
        /// preselected in the accent, and "Try 14 days for free".
        case reminder
        /// The same page with the reader's pick changed to three days.
        case reminderThreeDays

        var state: PaywallFeature.State {
            let species = BundledSpeciesRepository()
            let jellyfish = species.species(id: "jellyfish")
            var state: PaywallFeature.State
            switch self {
            case .value, .valueChosen:
                state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
                state.step = .value
                if self == .valueChosen {
                    state.chosenSpecies = jellyfish
                }
            case .showcasePastTarget:
                state = Self.tourState(jellyfish, name: "Pip")
                state.week = PaywallWeek(
                    counts: [10_800, 11_900, 12_400, 9_600, 11_300, 10_700, 11_000],
                    pace: StepPace(dailyAverage: 11_100, daysToGrowUp: 4)
                )
                state.hasReadWeek = true
            case .showcaseNoWeek:
                state = Self.tourState(jellyfish, name: "Pip")
                state.hasReadWeek = true
            case .showcaseReading:
                state = Self.tourState(jellyfish, name: "Pip")
            case .showcaseLongName:
                state = Self.tourState(species.species(id: "viperfish"), name: "Sir Reginald Bubblesworth Junior")
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .showcaseGate:
                state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
                // Chosen on the carousel a page earlier, as `creatureChosen` seats it.
                state.chosenSpecies = species.species(id: "octopus")
                state.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "octopus")
                state.step = .showcase
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .tourPlans:
                state = Self.tourState(jellyfish, name: "Pip")
            case .showcase:
                state = Self.tourState(jellyfish, name: "Pip")
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .plans:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .plans
            case .reminder, .reminderThreeDays:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .reminder
                // Fourteen days on from the suite's fixed day, so the rows' dates do not move
                // with the day the suite runs.
                state.reminderTrialEnd = Calendar.current.date(
                    byAdding: .day, value: PaywallFeature.freeTrialDays, to: PaywallFeatureSnapshotTests.parkNow
                )
                state.reminderLead = self == .reminderThreeDays ? .threeDays : .twoDays
            }
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            if self == .tourPlans {
                // The trial used up changes what the prices say, and nothing about the pages.
                state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
                state.step = .plans
            }
            state.priceLoadState = .loaded
            return state
        }

        /// Six recorded days averaging 4,300 and one with nothing on it: a plan of 4,800, and a
        /// first tank grown in about 8 days.
        static let ordinaryWeek = PaywallWeek(
            counts: [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300],
            pace: StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        )

        /// The paywall a tour opens once its companion page has chosen `species` and, when
        /// `name` is given, its naming page named it. On its first page: the showcase.
        private static func tourState(_ species: Species?, name: String?) -> PaywallFeature.State {
            PaywallFeature.State(
                entryPoint: .onboardingCompleted,
                presentation: .guided,
                companion: species.map {
                    .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id), name: name)
                }
            )
        }

        var label: String { rawValue }
    }

}
#endif
