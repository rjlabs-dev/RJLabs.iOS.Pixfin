#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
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
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { PaywallFeature() }
                    )
                }
                // reduceMotion: true freezes the subscribe CTA's attention pulse to its
                // deterministic static rim — the repeatForever breath has no stable
                // offscreen frame, and .ping's rest state is invisible (restingOpacity 0,
                // shrunk behind the button). Injected as a value because the
                // accessibilityReduceMotion environment key is read-only. Mirrors the Tank suite.
                let view = PaywallScreenContent(store: store, reduceMotion: true)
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

        var state: PaywallFeature.State {
            var state = PaywallFeature.State()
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
                state.errorMessage = PaywallFeature.purchaseFailedMessage
            case .withRestoreMessage:
                state.restoreMessage = PaywallFeature.restoreNothingToRestoreMessage
            case .pricesLoading:
                // No prices yet → redacted skeleton on every plan card.
                state.productInfos = [:]
                state.priceLoadState = .loading
            case .pricesFailed:
                // Fetch failed → skeleton plus the tap-to-retry control.
                state.productInfos = [:]
                state.priceLoadState = .failed
            }
            return state
        }

        var label: String { rawValue }
    }

}
#endif
