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

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { PaywallFeature() }
                    )
                }
                // The scroll content and the pinned bar, in the order the sheet
                // stacks them - the CTA, the relief line, the recovery card and the
                // feedback line all live in the bar now, so rendering the content
                // alone would drop every variant below `default` from coverage.
                // Both are intrinsic-height views, so `.sizeThatFits` still works
                // without the ScrollView that separates them at runtime.
                //
                // reduceMotion: true freezes the subscribe CTA's attention pulse to its
                // deterministic static rim — the repeatForever breath has no stable
                // offscreen frame, and .ping's rest state is invisible (restingOpacity 0,
                // shrunk behind the button). Injected as a value because the
                // accessibilityReduceMotion environment key is read-only. Mirrors the Tank suite.
                //
                // The hero over the prices draws the companion's carousel tank, whose water
                // is a particle field that renders nothing offscreen, so the particles are
                // off; and the tank's side is rounded to whole device pixels, so the scale is
                // pinned to the device the axis models, as the guided suite pins it.
                let view = VStack(spacing: 0) {
                    PaywallScreenContent(store: store, reduceMotion: true)
                    PaywallPurchaseBar(store: store, reduceMotion: true)
                }
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .environment(\.displayScale, device.displayScale)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                    .snapshotTankParticlesDisabled()
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case `default`
        case monthlySelected
        case lifetimeSelected
        case withError
        case withRestoreMessage
        case pricesLoading
        case pricesFailed
        case trialUnavailable
        case withRecovery
        case recoveryWithoutPrice
        case creatureChosen
        case stepPace
        case stepPaceUnhurried

        // `guidedPlans` / `guidedRecovery` are gone. They existed while the guided
        // flow's last page dropped the benefit rows, which made it a genuinely
        // different layout worth a baseline of its own. That page now renders the
        // standard content exactly, under the same pinned bar, so both cases were
        // byte-identical duplicates of `default` and `withRecovery` - eight
        // languages and two devices' worth of images restating what those two
        // already show. The guided flow's *own* pages are still covered, by
        // `GuidedVariant` below.

        var state: PaywallFeature.State {
            var state = PaywallFeature.State(entryPoint: .launchGate, presentation: .standard)
            // Seed the StoreKit-localized prices the running app loads on
            // `.onLoad` (the content view under test doesn't fire effects), so
            // the plan cards render real price lines. The price-load variants
            // below override this to exercise the skeleton + retry states.
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            state.priceLoadState = .loaded
            switch self {
            case .default:
                // Yearly is the default selectedPlan per PaywallFeature.State.init,
                // so this variant covers the most common entry-state.
                break
            case .monthlySelected:
                state.selectedPlan = .monthly
            case .lifetimeSelected:
                state.selectedPlan = .lifetime
            case .withError:
                state.errorMessage = .purchaseFailed
            case .withRestoreMessage:
                state.restoreMessage = .nothingToRestore
            case .pricesLoading:
                // No prices yet → redacted skeleton on every plan card.
                state.productInfos = [:]
                state.priceLoadState = .loading
            case .pricesFailed:
                // Fetch failed → skeleton plus the tap-to-retry control.
                state.productInfos = [:]
                state.priceLoadState = .failed
            case .trialUnavailable:
                // StoreKit reported this Apple ID has already used the yearly plan's
                // introductory offer: no trial on the plan row or the relief line, and
                // the CTA reads "Subscribe" rather than "Start my free week".
                state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
            case .withRecovery:
                // The user backed out of Apple's sheet from the yearly plan: the
                // transaction-abandonment card sits above the CTA offering monthly.
                state.showsRecovery = true
                state.hasOfferedRecovery = true
            case .recoveryWithoutPrice:
                // The same offer with monthly's price never resolved, so its button
                // falls back to the plain "Switch to monthly" instead of naming the
                // month's price. Reachable rather than contrived: a cancel needs no
                // successful product fetch - Subscribe stays live through a failed one
                // (the copy is optimistic), and purchase re-reads the product itself.
                // The retry control alongside is that failure's own, truthfully shown.
                state.productInfos = [:]
                state.priceLoadState = .failed
                state.showsRecovery = true
                state.hasOfferedRecovery = true
            case .creatureChosen:
                // A creature chosen on the new-tank gate's carousel: the hero over the
                // prices draws it in its tank, with no name to say, and the purchase button
                // carries it in its tank's water and keeps its height. Seated on this
                // standard-shaped state because the guided flow's plans page draws exactly
                // this content under exactly this bar; only the guided flow can make the
                // choice, which is why the reducer is not asked to.
                state.chosenSpecies = BundledSpeciesRepository().species(id: "jellyfish")
            case .stepPace:
                // Health had a week to give: the plan it sets under the hero's headline,
                // "Your plan: 4,800 steps a day", and what it would mean for a first tank -
                // "Your companion grows up in about 8 days", with no name, beside page one's
                // betta, since nobody has been chosen.
                state.week = GuidedVariant.ordinaryWeek
            case .stepPaceUnhurried:
                // Someone who walks little enough that the days would pass two weeks: the
                // plan stays, and "Every walk counts" replaces the number.
                state.week = PaywallWeek(
                    counts: [1_400, 1_600, 1_500, 0, 1_500, 1_450, 1_550],
                    pace: StepPace(dailyAverage: 1_500, daysToGrowUp: nil)
                )
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The guided flow's pages are viewport-sized, drawn one at a time as in onboarding, so
    /// they render through a hosting controller at device size rather than `.sizeThatFits`,
    /// composed behind the same backdrop `PaywallView` uses. The carousel, the walk page and
    /// the two trial pages are here, and the prices page three times: as a tour reaches it when
    /// the trial is used up, and as the tour's reader reaches it past the trial pages, with a
    /// short name and a name at the cap. Its whole height is `PaywallScreenContent` under the
    /// pinned bar, which is what every `Variant` above renders; these are what show where the
    /// fold falls under the hero. Nothing here sends `.onLoad` - `PaywallView` does, and it is
    /// not in these captures - so the seeded prices, week and notification answer drive the
    /// pages.
    ///
    /// **The back arrow is not in these captures**: it is a toolbar item of the navigation
    /// stack `PaywallView` builds, which is not here either. The UI tests cover it.
    ///
    /// `displayScale` is pinned to the device the axis models because the opening
    /// page's carousel and the trial offer's tank round their sides to whole device
    /// pixels, so an unpinned one would lay them out differently on a 3x host than a 2x
    /// one. It pins the layout only - the raster scale still comes from the runner.
    ///
    /// The trial offer's companion swims in a `CreatureShowcaseView`, whose `SpriteView`
    /// renders nothing offscreen, so the creature is drawn at rest
    /// (`snapshotCreatureScenesDisabled`).
    @Test(arguments: GuidedVariant.allCases, SnapshotLanguage.allCases)
    func snapshotGuided(variant: GuidedVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: variant.state, reducer: { PaywallFeature() })
                }
                let host = UIHostingController(
                    rootView: PaywallGuidedContent(store: store, reduceMotion: true)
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
                    named: "guided-\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The guided flow's opening page, its walk page, its trial offer, its trial reminder, and
    /// the flow after a tour that chose for an account that has used its trial. The prices page
    /// is the standard sheet's content under the same purchase bar, which the standard suite
    /// already covers. There were `trial` and `valueTrialUsed` variants once, for the trial
    /// timeline the trial offer and the trial reminder have since replaced.
    ///
    /// Every tour case is seeded through the init the tour's answers reach, rather than by
    /// writing them, so no case of this suite can seed another's; and the first-tank line is
    /// passed in rather than read from the persisted counter, for the same reason.
    enum GuidedVariant: String, CaseIterable, Sendable {
        /// The new-tank gate's first page, the one paywall that opens on the carousel.
        case value
        /// The first tank in the loop chosen: its ring and its check, and the creature on
        /// the Continue button. The row is at rest under the suite's Reduce Motion, so the
        /// jellyfish's tank is the one in view.
        case valueChosen
        /// The paywall the tour opens, on its first page: Pip the jellyfish in its tank over
        /// the card, the reader's week of 4,300 steps a day beside the plan's 8,000 in about
        /// six weeks, "Walk with Pip and reach 8,000 steps a day", and the three rows - Pip
        /// growing up in about 8 days, on the widget and the watch, and four others to collect.
        case walk
        /// A reader who already walks 11,100 a day: "Your plan" holds at 11,600 "Every day",
        /// and the headline asks them to stay above 8,000 rather than reach it.
        case walkPastTarget
        /// A reader Health gave no week for: "Your start", day one at the 5,000 the tour's
        /// answers set, its bars drawn as outlines, and the growing row with no number in it.
        case walkNoWeek
        /// The first frame, before Health has answered: the card as a placeholder.
        case walkReading
        /// The tallest the page gets: a name at the 32-character cap in the headline and in two
        /// of the rows, over the viperfish.
        case walkLongName
        /// A new-tank gate's reader one page on from the carousel, where they chose the
        /// octopus: its tank on the card, and every line without a name, since nobody has
        /// named it yet.
        case walkGate
        /// The paywall the tour opens once its companion page has chosen, for an account
        /// that has used its trial: the prices straight after the walk page, and the tour's
        /// creature on the purchase button. With no free week to offer, the hero walks with
        /// the companion by the name the tour gave it: "Walk with Pip".
        case tourPlans
        /// The prices the tour's reader reaches past the two trial pages: the hero's jellyfish
        /// the tour named "Pip", "Start your free week with Pip", and the plan a week of 4,300
        /// steps sets - "Your plan: 4,800 steps a day" and "Pip grows up in about 8 days" - over
        /// the three plans, the yearly one carrying "7 DAYS FREE" across its top and its price
        /// a month. At the device's own size, so the fold under the plans is drawn: on the
        /// 375 pt phone the axis models, all three rows, Restore and Redeem sit above the pinned
        /// bar in English.
        case plans
        /// The tallest the hero gets: a name at the 32-character cap in both the headline and
        /// the plan's second line, over the viperfish. Where the fold falls then is the question.
        case plansLongName
        /// The paywall the tour opens, a page on from the walk page: the free week, over the
        /// jellyfish the tour named "Pip", at its first stage - a polyp - in its tank.
        case trialOffer
        /// The same page under a name at the 32-character cap, the longest line it can have,
        /// over the viperfish's hatchling, the widest first stage in the catalog.
        case trialOfferLongName
        /// A launch gate's reader whose tour chose nobody and who has never started a tank:
        /// page one's betta in its tank, and "Your first tank starts today".
        case trialOfferFirstTank
        /// A new-tank gate's reader who chose the octopus on the carousel and has raised
        /// creatures before: "Your next tank starts today", over the octopus's moonlit reef.
        case trialOfferNextTank
        /// The tour's paywall one page on: the promise of a reminder over the free week's
        /// timeline, whose first stop says Pip's tank starts. Notifications are on, as the
        /// tour's page 16 leaves them for most readers, so there is no line under the title.
        case trialReminder
        /// The tallest the page gets: a name at the 32-character cap in the first stop, and
        /// notifications off, so "As long as notifications are on" sits under the title.
        case trialReminderLongName
        /// A new-tank gate's reader with no name to say: "Your next tank starts."
        case trialReminderNextTank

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
            case .walk:
                state = Self.tourState(jellyfish, name: "Pip")
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .walkPastTarget:
                state = Self.tourState(jellyfish, name: "Pip")
                state.week = PaywallWeek(
                    counts: [10_800, 11_900, 12_400, 9_600, 11_300, 10_700, 11_000],
                    pace: StepPace(dailyAverage: 11_100, daysToGrowUp: 4)
                )
                state.hasReadWeek = true
            case .walkNoWeek:
                state = Self.tourState(jellyfish, name: "Pip")
                state.hasReadWeek = true
            case .walkReading:
                state = Self.tourState(jellyfish, name: "Pip")
            case .walkLongName:
                state = Self.tourState(species.species(id: "viperfish"), name: "Sir Reginald Bubblesworth Junior")
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .walkGate:
                state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
                // Chosen on the carousel a page earlier, as `creatureChosen` seats it.
                state.chosenSpecies = species.species(id: "octopus")
                state.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "octopus")
                state.step = .walk
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .tourPlans:
                state = Self.tourState(jellyfish, name: "Pip")
            case .plans:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .plans
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .plansLongName:
                state = Self.tourState(species.species(id: "viperfish"), name: "Sir Reginald Bubblesworth Junior")
                state.step = .plans
                state.week = Self.ordinaryWeek
                state.hasReadWeek = true
            case .trialOffer:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .trialOffer
            case .trialOfferLongName:
                state = Self.tourState(species.species(id: "viperfish"), name: "Sir Reginald Bubblesworth Junior")
                state.step = .trialOffer
            case .trialOfferFirstTank:
                state = PaywallFeature.State(
                    entryPoint: .launchGate,
                    presentation: .guided,
                    companion: nil,
                    startsFirstTank: true
                )
                state.step = .trialOffer
            case .trialOfferNextTank:
                state = PaywallFeature.State(
                    entryPoint: .newTankGate,
                    presentation: .guided,
                    companion: nil,
                    startsFirstTank: false
                )
                // Chosen on the carousel a page earlier, as `creatureChosen` seats it.
                state.chosenSpecies = species.species(id: "octopus")
                state.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "octopus")
                state.step = .trialOffer
            case .trialReminder:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .trialReminder
                state.notificationAuthorization = .authorized
            case .trialReminderLongName:
                state = Self.tourState(species.species(id: "viperfish"), name: "Sir Reginald Bubblesworth Junior")
                state.step = .trialReminder
                state.notificationAuthorization = .denied
            case .trialReminderNextTank:
                state = PaywallFeature.State(
                    entryPoint: .newTankGate,
                    presentation: .guided,
                    companion: nil,
                    startsFirstTank: false
                )
                state.chosenSpecies = species.species(id: "octopus")
                state.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "octopus")
                state.step = .trialReminder
                state.notificationAuthorization = .authorized
            }
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            if self == .tourPlans {
                // The trial used up takes the trial offer off the flow and leaves the prices
                // alone, which is what the reducer moves a reader to when StoreKit says so.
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
        /// `name` is given, its naming page named it. On its first page: the walk page.
        private static func tourState(_ species: Species?, name: String?) -> PaywallFeature.State {
            PaywallFeature.State(
                entryPoint: .onboardingCompleted,
                presentation: .guided,
                companion: species.map {
                    .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id), name: name)
                },
                startsFirstTank: true
            )
        }

        var label: String { rawValue }
    }

}
#endif
