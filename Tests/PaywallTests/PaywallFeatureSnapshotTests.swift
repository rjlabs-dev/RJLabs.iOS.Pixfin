#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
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
                // introductory offer: no trial callout on the comparison card, no
                // trial tail on the plan row, and the CTA drops "Start free trial".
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
            }
            return state
        }

        var label: String { rawValue }
    }

    /// The guided flow's first two pages are viewport-sized (a `.page` TabView, as in
    /// onboarding), so they render through a hosting controller at device size rather
    /// than `.sizeThatFits`, composed behind the same backdrop `PaywallView` uses.
    /// Only those two are here: the third page is `PaywallScreenContent` under the
    /// pinned bar, which is what every `Variant` above already renders at full
    /// height. Inert services keep `.onLoad`'s fetch suspended, so the seeded prices
    /// and eligibility drive the pages.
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

    enum GuidedVariant: String, CaseIterable, Sendable {
        case value
        case trial
        case valueTrialUsed

        var state: PaywallFeature.State {
            var state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
            state.productInfos = SubscriptionProductInfo.mocksByPlan
            state.priceLoadState = .loaded
            switch self {
            case .value:
                state.step = .value
            case .trial:
                state.step = .trial
            case .valueTrialUsed:
                // StoreKit reported the trial used up: the opening page drops its
                // trial line, and the trial page no longer exists in the pager.
                state.step = .value
                state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
            }
            return state
        }

        var label: String { rawValue }
    }

}
#endif
