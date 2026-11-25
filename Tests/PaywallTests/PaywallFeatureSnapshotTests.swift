#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Paywall

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct PaywallFeatureSnapshotTests {

    /// A fixed date for the pages' dependencies.
    nonisolated static let snapshotDate = Date(timeIntervalSince1970: 1_790_251_200)

    /// The prices page, the standard sheet's only page and the guided flow's last. It is laid out
    /// to fit the screen, so the hosting controller renders it at the device's own size.
    ///
    /// **The navigation bar is not in these captures**, Restore included: it belongs to the
    /// navigation stack `PaywallView` builds, which is not here. The UI tests cover it. The
    /// status bar's height is the device's top safe-area inset, and the home indicator's its
    /// bottom one, standing in for the window's that `PaywallView` reads, so the headline never
    /// runs up under the status bar, and the purchase button stands clear of the home indicator.
    ///
    /// Reduce Motion is injected as a value because the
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
    /// the launch gate with nobody chosen uses the general heading.
    ///
    /// `lifetimeSelected` is gone with the Lifetime card, and `stepPace` / `stepPaceUnhurried`
    /// with the plan the old hero said under its headline, which moved to the showcase (gone
    /// since 2026-11-20). `withRecovery` and `recoveryWithoutPrice` went with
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
                // The monthly card in the accent and the yearly one in grey, with
                // "Cancel anytime" over the button as on yearly.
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
                // Fetch failed: the skeleton plus the tap-to-retry control.
                state.productInfos = [:]
                state.priceLoadState = .failed
            case .creatureChosen:
                // A creature chosen before the paywall - the tank kept at the new-tank
                // flow's door - greets the reader. Seated on this standard-shaped state
                // because only the guided flow is handed a choice.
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
        /// over the button with the tour's jellyfish on it, and "14 days free, then $22.99 a
        /// year" over Terms · Privacy · Restore · Redeem under it.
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
                state.productInfos[.yearlyDiscount] = SubscriptionProductInfo.mocksByPlan[.yearlyDiscount]?.withoutFreeTrial()
            case .cancelled:
                state.errorMessage = .purchaseCancelled
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The guided flow's pages are viewport-sized, drawn one at a time as in onboarding, so
    /// they render through a hosting controller at device size, composed behind the same
    /// backdrop `PaywallView` uses. The carousel is here, and the prices page twice, with the
    /// tour's companion: with the free trial and with it used up. Nothing here sends `.onLoad` -
    /// `PaywallView` does, and it is not in these captures - so the seeded prices drive the
    /// pages.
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
    /// The prices page's companion swims in a `CreatureShowcaseView`, whose `SpriteView` renders
    /// nothing offscreen, so the creature is drawn at rest (`snapshotCreatureScenesDisabled`).
    /// The inactive scene phase keeps Pixfin on its first line.
    @Test(arguments: GuidedVariant.allCases, SnapshotLanguage.allCases)
    func snapshotGuided(variant: GuidedVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let (store, snapshotDependencies) = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                    $0.date = .constant(Self.snapshotDate)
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
                    .environment(\.scenePhase, .inactive)
                    .preferredColorScheme(theme.colorScheme)
                    .snapshotGlassDisabled()
                    .snapshotTankParticlesDisabled()
                    .snapshotCreatureScenesDisabled()
                    // Pass the configured values so SwiftUI can install them during rendering.
                    .environment(\.dependencies, snapshotDependencies)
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

    /// The guided flow's opening page, and the prices with a companion chosen. The prices page's
    /// other states are `Variant`'s. The showcase had six variants here (`showcasePastTarget`,
    /// `showcaseNoWeek`, `showcaseReading`, `showcaseLongName`, `showcaseGate`, `showcase`) and the
    /// reminder page two (`reminder`, `reminderThreeDays`) until both pages went on 2026-11-20.
    ///
    /// Every tour case is seeded through the init the tour's answers reach, rather than by
    /// writing them, so no case of this suite can seed another's.
    ///
    /// `value` and `valueChosen`, the new-tank gate's carousel, went with it on 2026-11-24.
    enum GuidedVariant: String, CaseIterable, Sendable {
        /// The tour's companion greeting and prices for an account that has used its trial.
        case tourPlans
        /// The first-stage jellyfish and its greeting above the plans, with the trial available.
        case plans
        /// The new-tank gate after a finished tank: Pixfin and the grown creature above the
        /// plans, on the recap's first line.
        case recap

        var state: PaywallFeature.State {
            let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")
            var state: PaywallFeature.State
            switch self {
            case .tourPlans, .plans:
                state = Self.tourState(jellyfish, name: "Pip")
                state.step = .plans
            case .recap:
                let goldfish = BundledSpeciesRepository().species(id: "goldfish")
                state = PaywallFeature.State(
                    entryPoint: .newTankGate,
                    presentation: .guided,
                    companion: jellyfish.map {
                        .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id), name: "Pip")
                    },
                    recap: goldfish.map {
                        PaywallFeature.Recap(
                            name: "Bubbles", species: $0, variantID: nil,
                            days: 12, steps: 41_203, speciesFound: 3, speciesTotal: 32
                        )
                    }
                )
                state.step = .plans
            }
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            if self == .tourPlans {
                // The trial used up changes what the prices say, and nothing about the pages.
                state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withoutFreeTrial()
            }
            state.priceLoadState = .loaded
            return state
        }

        /// The paywall following a tour whose companion page chose `species` and, when `name` is
        /// given, whose naming page named it.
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
