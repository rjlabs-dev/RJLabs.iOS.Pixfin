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
                let view = VStack(spacing: 0) {
                    PaywallScreenContent(store: store)
                    PaywallPurchaseBar(store: store, reduceMotion: true)
                }
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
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
                // A creature chosen on the guided flow's first page: the purchase button
                // carries it, in its tank's water, and keeps its height. Seated on this
                // standard-shaped state because the guided flow's plans page draws exactly
                // this content under exactly this bar; only the guided flow can make the
                // choice, which is why the reducer is not asked to.
                state.chosenSpecies = BundledSpeciesRepository().species(id: "jellyfish")
            case .stepPace:
                // Health had a week to give: the reader's own daily average over the
                // prices, and what it would mean for a first tank.
                state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
            case .stepPaceUnhurried:
                // Someone who walks little enough that the days would pass two weeks:
                // their average stays, and an encouraging line replaces the number.
                state.stepPace = StepPace(dailyAverage: 1_500, daysToGrowUp: nil)
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The guided flow's opening page is viewport-sized (a `.page` TabView, as in
    /// onboarding), so it renders through a hosting controller at device size rather
    /// than `.sizeThatFits`, composed behind the same backdrop `PaywallView` uses.
    /// Only that page is here, and the flow after a tour that chose: the second page is
    /// `PaywallScreenContent` under the pinned bar, which is what every `Variant` above
    /// already renders at full height. Inert services keep `.onLoad`'s fetch suspended,
    /// so the seeded prices drive the page.
    ///
    /// `displayScale` is pinned to the device the axis models because the opening
    /// page's carousel rounds its cells to whole device pixels, so an unpinned one
    /// would lay the row out differently on a 3x host than a 2x one. It pins the
    /// layout only - the raster scale still comes from the runner.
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

    /// The guided flow's opening page, and the flow after a tour that chose. Its second
    /// page is the standard sheet's content under the same purchase bar, which the
    /// standard suite already covers. There were `trial` and `valueTrialUsed` variants
    /// too, until the trial page was removed and the flow stopped depending on whether a
    /// trial is on offer.
    enum GuidedVariant: String, CaseIterable, Sendable {
        case value
        /// The first tank in the loop chosen: its ring and its check, and the creature on
        /// the Continue button. The row is at rest under the suite's Reduce Motion, so the
        /// jellyfish's tank is the one in view.
        case valueChosen
        /// The paywall the tour opens once its companion page has chosen: the prices
        /// alone, one page with no dots under it and no room kept for them, and the
        /// tour's creature on the purchase button. Seeded through the init the tour's
        /// answers reach, rather than by writing them, so no case of this suite can seed
        /// another's.
        case tourPlans

        var state: PaywallFeature.State {
            let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")
            var state: PaywallFeature.State
            switch self {
            case .value, .valueChosen:
                state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
                state.step = .value
                if self == .valueChosen {
                    state.chosenSpecies = jellyfish
                }
            case .tourPlans:
                state = PaywallFeature.State(
                    entryPoint: .onboardingCompleted,
                    presentation: .guided,
                    companion: jellyfish.map {
                        .init(species: $0, journeyID: CreatureCarouselRoster.journeyID(of: $0.id))
                    }
                )
            }
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            state.priceLoadState = .loaded
            return state
        }

        var label: String { rawValue }
    }

}
#endif
